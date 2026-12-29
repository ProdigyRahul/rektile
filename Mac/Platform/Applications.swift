import AppKit

/// Local applications only. Built-in launcher shortcuts never run a shell,
/// interpret an arbitrary URL, or start another application during preview.
enum LocalApplication: String, CaseIterable {
    case terminal, browser, finder, music, calendar, mail, messages, photos, editor

    @MainActor var url: URL? {
        let workspace = NSWorkspace.shared
        let bundle: String
        switch self {
        case .browser:
            if let probe = URL(string: "https://example.invalid"),
                let handler = workspace.urlForApplication(toOpen: probe)
            {
                return handler
            }
            bundle = "com.apple.Safari"
        case .terminal: bundle = "com.apple.Terminal"
        case .finder: bundle = "com.apple.finder"
        case .music: bundle = "com.apple.Music"
        case .calendar: bundle = "com.apple.iCal"
        case .mail: bundle = "com.apple.mail"
        case .messages: bundle = "com.apple.MobileSMS"
        case .photos: bundle = "com.apple.Photos"
        case .editor: bundle = "com.apple.TextEdit"
        }
        return workspace.urlForApplication(withBundleIdentifier: bundle)
    }
}

extension Controller {
    func openApplication(_ name: String) throws {
        guard let app = LocalApplication(rawValue: name) else { throw EngineError.invalidCommand }
        guard isLive, desktop.registersGlobalKeys else {
            notify("Preview · Open " + name.capitalized)
            return
        }
        guard let location = app.url else { throw SettingsError("This application isn’t installed.") }
        launchApplication(at: location)
    }

    /// Goes to the app's last used window, on whichever workspace it is. If
    /// the app is in front already, this steps through its windows.
    func showApplication(_ bundleID: String, activate: Bool) throws {
        let own = engine.tiles.filter { !$0.sleeping && labels[$0.id]?.bundleID == bundleID }
        if let current = own.firstIndex(where: { $0.id == engine.selected }) {
            if own.count > 1 { try dispatch("raise \(own[(current + 1) % own.count].id)", activate: activate) }
        } else if let last = own.max(by: { $0.recency < $1.recency }) {
            try dispatch("raise \(last.id)", activate: activate)
        } else if !isLive || !desktop.registersGlobalKeys {
            notify("Preview · Open " + InstalledApplication.name(of: bundleID))
        } else if let location = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            launchApplication(at: location)
        } else {
            throw SettingsError("This application isn’t installed.")
        }
    }

    func addAppKey(_ bundleID: String) throws {
        let command = "open-app " + bundleID
        if input.apps?.contains(where: { $0.bundleID == bundleID }) != true {
            try changeSnapping { $0.apps = ($0.apps ?? []) + [.init(bundleID: bundleID)] }
        }
        record(command)
    }

    func removeAppKey(_ bundleID: String) throws {
        try changeSnapping { choice in
            choice.apps?.removeAll { $0.bundleID == bundleID }
            if choice.apps?.isEmpty == true { choice.apps = nil }
        }
    }

    func launchApplication(at location: URL) {
        guard isLive, desktop.registersGlobalKeys, location.isFileURL, location.pathExtension == "app" else {
            return
        }
        Task { [weak self] in
            do {
                _ = try await NSWorkspace.shared.openApplication(at: location, configuration: .init())
            } catch { self?.notify("The application couldn’t be opened.") }
        }
    }
}

struct InstalledApplication: Sendable, Equatable {
    let bundleID: String
    let name: String
    let url: URL

    static var roots: [URL] {
        let system = [
            "/System/Applications", "/System/Applications/Utilities", "/Applications",
            "/Applications/Utilities",
        ]
        .map { URL(fileURLWithPath: $0, isDirectory: true) }
        return system + [
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                "Applications", isDirectory: true)
        ]
    }

    static func open(_ bundleID: String) async throws {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            throw SettingsError("\(bundleID) isn’t installed.")
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    static func name(of bundleID: String) -> String {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        return url?.deletingPathExtension().lastPathComponent ?? bundleID
    }

    /// Asks for one app in a system dialog.
    @MainActor static func choose(prompt: String) -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = prompt
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return Bundle(url: url)?.bundleIdentifier
    }

    /// Never crawl documents or recurse into app bundles. Keep the launch
    /// list in memory only for the duration of a live Omarchy session.
    static func discover(in folders: [URL]) -> [Self] {
        var result: [Self] = []
        var known = Set<String>()
        let files = FileManager.default
        for folder in folders {
            let apps =
                (try? files.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                    options: [.skipsHiddenFiles])) ?? []
            for url in apps where url.pathExtension == "app" {
                if Task.isCancelled { return [] }
                guard let properties = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                    properties.isDirectory == true, properties.isSymbolicLink != true,
                    let bundleID = Bundle(url: url)?.bundleIdentifier, !bundleID.isEmpty,
                    !bundleID.hasPrefix("app.rektile."), known.insert(bundleID).inserted
                else { continue }
                result.append(
                    Self(bundleID: bundleID, name: url.deletingPathExtension().lastPathComponent, url: url))
            }
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension Controller {
    func updateLauncher() {
        catalogTask?.cancel()
        catalogTask = nil
        installedApps = []
        guard isLive, input.keymap == .omarchy, desktop.registersGlobalKeys else { return }
        let load = Task.detached(priority: .utility) {
            InstalledApplication.discover(in: InstalledApplication.roots)
        }
        catalogTask = Task { [weak self] in
            let found = await withTaskCancellationHandler(
                operation: { await load.value }, onCancel: { load.cancel() })
            guard let self, !Task.isCancelled, self.isLive, self.input.keymap == .omarchy else { return }
            self.installedApps = found
        }
    }

    func launchSelection(_ application: InstalledApplication) {
        guard isLive, input.keymap == .omarchy, installedApps.contains(application),
            Bundle(url: application.url)?.bundleIdentifier == application.bundleID
        else {
            notify("The app list changed. Reopen Quick Actions.")
            return
        }
        launchApplication(at: application.url)
    }
}
