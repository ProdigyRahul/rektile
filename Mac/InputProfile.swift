import Foundation
import RektileBlood

enum Keymap: String, CaseIterable, Codable, Identifiable {
    case rektile, personal, aerospace, omarchy, rectangle, spectacle
    var manual: Bool { self == .rectangle || self == .spectacle }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rektile: "Rektile"
        case .personal: "My AeroSpace config"
        case .aerospace: "AeroSpace defaults"
        case .omarchy: "Omarchy for Mac"
        case .rectangle: "Rectangle"
        case .spectacle: "Spectacle"
        }
    }
}

struct InputProfile: Codable, Equatable {
    var keymap: Keymap = .rektile
    var rectangle = false
    var snapEdges = false
    var snap: SnapPreferences?
    /// Drags and scrolls with ⌃⌘. Part of the Omarchy keymap, an option in others.
    var gestures: Bool?
    /// Shortcuts with ⌥ use the left key only.
    var rightOptionTypes: Bool?
    var hidesTabs: Bool?
    var hidesModeKeys: Bool?
    /// Raise floating windows again after a tile beside the focused one covered them.
    var liftsFloats: Bool?
    /// Draws a line around the window with the keyboard.
    var outline: FocusOutline.Mode?
    /// Offer the other windows for the space beside a snapped one.
    var suggestsWindows: Bool?
    /// Offers a rule for a correction that keeps coming back. On unless false.
    var suggestsRules: Bool?
    var plans: [WindowPlan]?
    var apps: [AppKey]?

    /// A key that brings an application to the front, whatever the keymap.
    struct AppKey: Codable, Equatable {
        var bundleID: String
        var keys = "off"
    }

    var usesGestures: Bool { gestures ?? (keymap == .omarchy) }
}

struct AeroProfile: Sendable {
    struct Pin: Sendable {
        private(set) var workspace = ""
        private(set) var patterns: [String] = []
    }
    struct GapOverride: Sendable {
        private(set) var monitor = ""
        private(set) var key = ""
        private(set) var value: Int16 = 0
    }
    struct Route: Sendable {
        private(set) var bundle = ""
        private(set) var workspace = ""
        private(set) var floating = false
        private(set) var setLayout = false
        private(set) var more = false
        private(set) var conditions: [Condition] = []
    }
    // The reader requires every field, so these initial values are never used.
    private(set) var overrides: [GapOverride] = []
    private(set) var names: [String] = []
    private(set) var modes: [String] = []
    private(set) var shortcuts: [Shortcut] = []
    private(set) var pins: [Pin] = []
    private(set) var routes: [Route] = []
    private(set) var inner: Int64 = 0
    private(set) var vertical: Int32 = 0
    private(set) var left: Int64 = 0
    private(set) var right: Int32 = 0
    private(set) var top: Int32 = 0
    private(set) var bottom: Int32 = 0
    private(set) var padding: Int32 = 0
    private(set) var orientation = ""
    private(set) var root = ""
    private(set) var preset = ""
    private(set) var mouse = ""
    private(set) var unhide = false
    private(set) var flatten = false
    private(set) var opposite = false
    private(set) var watch = false
    private(set) var warnings: [String] = []
    private(set) var aliases: [String: String] = [:]
    private(set) var focusMouse = false
    private(set) var onFocus: [String] = []
    private(set) var onMode: [String] = []
    private(set) var onStart: [String] = []

    var appRules: [AppRule] {
        var seen: Set<String> = []
        return routes.compactMap { route in
            guard !route.bundle.isEmpty, seen.insert(route.bundle).inserted else { return nil }
            return AppRule(
                bundleID: route.bundle, behavior: route.floating ? .float : .tile,
                workspace: names.firstIndex(of: route.workspace).map { $0 + 1 })
        }
    }

    static func read(_ file: URL) throws -> Self {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        return try parse(input.read(upToCount: 262_145) ?? Data())
    }

    static func parse(_ data: Data) throws -> Self {
        guard data.count <= 262_144 else { throw SettingsError("AeroSpace file exceeds 256 KiB.") }
        let profile = try data.withUnsafeBytes { input in
            try EngineReader.call(
                capacity: 1_048_576, failure: SettingsError("AeroSpace profile is too large to load."),
                { rt_aero_profile(input.bindMemory(to: UInt8.self).baseAddress, input.count, $0, $1) },
                read: { try Self(reading: &$0) })
        }
        guard !profile.names.isEmpty, profile.names.count <= 128,
            profile.shortcuts.allSatisfy({ Chord($0.keys, modal: $0.mode != "main") != nil })
        else { throw SettingsError("Unsupported keyboard or workspace mapping.") }
        return profile
    }

    static func stockURL() throws -> URL { try AppResource.url("AeroSpace-default", "toml") }

    static func personalURL() throws -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let config =
            ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].flatMap {
                $0.isEmpty ? nil : URL(fileURLWithPath: $0)
            } ?? home.appendingPathComponent(".config")
        let files = [
            home.appendingPathComponent(".aerospace.toml"),
            config.appendingPathComponent("aerospace/aerospace.toml"),
        ]
        .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard files.count == 1, let file = files.first else {
            throw SettingsError(
                files.isEmpty
                    ? "No AeroSpace TOML file found."
                    : "Two AeroSpace TOML files found. Keep only one configuration.")
        }
        return file
    }

    static func load(_ source: Keymap) throws -> Self? {
        switch source {
        case .rektile, .rectangle, .spectacle: nil
        case .aerospace: try read(stockURL())
        case .omarchy: try read(AppResource.url("Omarchy", "toml"))
        case .personal: try read(personalURL())
        }
    }
}

extension AeroProfile {
    init(reading input: inout EngineReader) throws {
        try input.object(27) { name, value in
            switch name {
            case "overrides": overrides = try value.array { try GapOverride(reading: &$0) }
            case "names": names = try value.strings()
            case "modes": modes = try value.strings()
            case "shortcuts": shortcuts = try value.array { try Shortcut(reading: &$0) }
            case "pins": pins = try value.array { try Pin(reading: &$0) }
            case "routes": routes = try value.array { try Route(reading: &$0) }
            case "inner": inner = try value.integer()
            case "vertical": vertical = try value.integer()
            case "left": left = try value.integer()
            case "right": right = try value.integer()
            case "top": top = try value.integer()
            case "bottom": bottom = try value.integer()
            case "padding": padding = try value.integer()
            case "orientation": orientation = try value.string()
            case "root": root = try value.string()
            case "preset": preset = try value.string()
            case "mouse": mouse = try value.string()
            case "unhide": unhide = try value.bool()
            case "flatten": flatten = try value.bool()
            case "opposite": opposite = try value.bool()
            case "watch": watch = try value.bool()
            case "warnings": warnings = try value.strings()
            case "aliases": aliases = try value.dictionary()
            case "focus_mouse": focusMouse = try value.bool()
            case "on_focus": onFocus = try value.strings()
            case "on_mode": onMode = try value.strings()
            case "on_start": onStart = try value.strings()
            default: return false
            }
            return true
        }
    }
}

extension AeroProfile.Pin {
    init(reading input: inout EngineReader) throws {
        try input.object(2) { name, value in
            switch name {
            case "workspace": workspace = try value.string()
            case "patterns": patterns = try value.strings()
            default: return false
            }
            return true
        }
    }
}

extension AeroProfile.GapOverride {
    init(reading input: inout EngineReader) throws {
        try input.object(3) { name, field in
            switch name {
            case "monitor": monitor = try field.string()
            case "key": key = try field.string()
            case "value": value = try field.integer()
            default: return false
            }
            return true
        }
    }
}

extension AeroProfile.Route {
    init(reading input: inout EngineReader) throws {
        try input.object(6) { name, value in
            switch name {
            case "bundle": bundle = try value.string()
            case "workspace": workspace = try value.string()
            case "floating": floating = try value.bool()
            case "set_layout": setLayout = try value.bool()
            case "more": more = try value.bool()
            case "conditions": conditions = try value.array { try AeroProfile.Condition(reading: &$0) }
            default: return false
            }
            return true
        }
    }
}

extension SettingsStore {
    var profileURL: URL { directory.appendingPathComponent("profile.json") }

    func readProfile() throws -> (profile: InputProfile, revision: Revision) {
        guard FileManager.default.fileExists(atPath: profileURL.path) else { return (.init(), Revision()) }
        let url = profileURL.resolvingSymlinksInPath()
        guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw SettingsError("The input profile must be a regular file.")
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: 1_048_577) ?? Data()
        guard data.count <= 1_048_576 else { throw SettingsError("Input profile exceeds 1 MiB.") }
        let profile = try JSONDecoder().decode(InputProfile.self, from: data)
        return (profile, Revision(data: data))
    }

    func saveProfile(_ profile: InputProfile, replacing revision: Revision) throws -> Revision {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(profile) + Data([10])
        guard data.count <= 1_048_576 else { throw SettingsError("Input profile exceeds 1 MiB.") }
        guard try readProfile().revision == revision else { throw WriteError.changed }
        try data.write(to: profileURL.resolvingSymlinksInPath(), options: .atomic)
        return Revision(data: data)
    }
}

enum AppResource {
    static func url(_ name: String, _ type: String) throws -> URL {
        if let file = Bundle.main.url(forResource: name, withExtension: type) { return file }
        #if DEBUG || REKTILE_TEST_BUILD
            let here = URL(fileURLWithPath: #filePath)
            return here.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Resources/" + name + "." + type)
        #else
            throw SettingsError("Missing bundled file " + name + "." + type)
        #endif
    }
}
