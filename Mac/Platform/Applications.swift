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
