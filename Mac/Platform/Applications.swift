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
                    !bundleID.hasPrefix("app.raktile."), known.insert(bundleID).inserted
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
