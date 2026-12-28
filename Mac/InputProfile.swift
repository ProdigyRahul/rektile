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
    var gestures: Bool?
    var plans: [WindowPlan]?
}

struct AeroProfile: Decodable, Sendable {
    struct Pin: Decodable, Sendable {
        let workspace: String
        let patterns: [String]
    }
    struct GapOverride: Decodable, Sendable {
        let monitor: String
        let key: String
        let value: Int16
    }
    let overrides: [GapOverride]
    struct Route: Decodable, Sendable {
        let bundle: String
        let workspace: String
        let floating: Bool
        private enum CodingKeys: String, CodingKey {
            case bundle, workspace, floating, more, conditions
            case setLayout = "set_layout"
        }
        let setLayout: Bool
        let more: Bool
        let conditions: [Condition]
    }
    let names: [String]
    let modes: [String]
    let shortcuts: [Shortcut]
    let pins: [Pin]
    let routes: [Route]
    let inner: Int64
    let vertical: Int32
    let left: Int64
    let right: Int32
    let top: Int32
    let bottom: Int32
    let padding: Int32
    let orientation: String
    let root: String
    let preset: String
    let mouse: String
    let unhide: Bool
    let flatten: Bool
    let opposite: Bool
    let watch: Bool
    let warnings: [String]
    let aliases: [String: String]
    let focusMouse: Bool
    let onFocus: [String]
    let onMode: [String]
    let onStart: [String]
    private enum CodingKeys: String, CodingKey {
        case overrides, names, modes, shortcuts, pins, routes, inner, vertical, left, right, top, bottom
        case padding, orientation, root, preset, unhide, flatten, opposite, mouse, watch, warnings, aliases
        case focusMouse = "focus_mouse"
        case onFocus = "on_focus"
        case onMode = "on_mode"
        case onStart = "on_start"
    }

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
        let capacity = 1_048_576
        // Blood writes a prefix and returns its length. Avoid dirtying
        // every page of the maximum output buffer for a small profile.
        let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: capacity)
        defer { buffer.deallocate() }
        let n = data.withUnsafeBytes {
            rt_aero_profile($0.bindMemory(to: UInt8.self).baseAddress, $0.count, buffer.baseAddress, capacity)
        }
        let trap = blood_last_trap_code()
        guard trap == 0 else { throw EngineError.trap(trap) }
        guard n != 0, n <= capacity, n >= -capacity else {
            throw SettingsError("AeroSpace profile is too large to load.")
        }
        if n < 0 { throw SettingsError(String(decoding: buffer.prefix(Int(-n)), as: UTF8.self)) }
        let decoder = JSONDecoder()
        let profile = try decoder.decode(Self.self, from: Data(buffer.prefix(Int(n))))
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
