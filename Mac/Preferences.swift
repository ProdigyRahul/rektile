import Foundation
import RektileBlood

struct DeskSettings: Encodable, Equatable, Sendable {
    var name: String
    var layout: String
    var ratio: Int64

    var arrangement: Arrangement {
        Arrangement.allCases.first { $0.name == layout } ?? .tall
    }
}

struct KeyOverride: Codable, Equatable, Sendable {
    var command: String
    var keys: String
}

struct Shortcut: Identifiable, Equatable, Sendable {
    let command: String
    let title: String
    let group: String
    let keys: String
    var mode = "main"
    var then: [String] = []
    var id: String { mode + "/" + command + "/" + keys }
    var sequence: [String] { [command] + then }
    /// The bundle identifier of the app that this one opens.
    var application: String? {
        command.hasPrefix("open-app ") ? String(command.dropFirst("open-app ".count)) : nil
    }
}

extension Shortcut {
    init(reading input: inout EngineReader) throws {
        var command = ""
        var title = ""
        var group = ""
        var keys = ""
        var mode = ""
        var then: [String] = []
        try input.object(6) { name, value in
            switch name {
            case "command": command = try value.string()
            case "title": title = try value.string()
            case "group": group = try value.string()
            case "keys": keys = try value.string()
            case "mode": mode = try value.string()
            case "then": then = try value.strings()
            default: return false
            }
            return true
        }
        self.init(command: command, title: title, group: group, keys: keys, mode: mode, then: then)
    }
}

struct Preferences: Encodable, Equatable, Sendable {
    let version: Int
    var gap: Int64
    var margin: Int64
    var smart: Bool
    /// The widest a lone window may be, in points. Zero means no limit.
    var soloWidth: UInt16
    var focusFollowsMouse: Bool
    /// How many fingers swipe between workspaces. Zero turns it off.
    var swipeFingers: Int
    var workspaceIndicator: Bool
    var floatNewWindows: Bool
    /// Return to the previous workspace after a long press of a workspace key.
    var peekWorkspaces: Bool
    /// Keep one arrangement for each set of connected displays.
    var restoreDisplays: Bool
    var displays: [DisplaySplit]
    var modifier: String
    var workspaces: [DeskSettings]
    var rules: [AppRule]
    var bindings: [KeyOverride]

    func name(for page: UInt64) -> String {
        guard page > 0 && page <= workspaces.count else { return "Workspace \(page)" }
        let text = workspaces[Int(page) - 1].name.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "Workspace \(page)" : text
    }

    func makeEngine() -> Engine {
        var model = Engine()
        model.session.gap = gap
        model.session.margin = margin
        model.session.smart = smart
        model.session.solo = soloWidth
        for (index, workspace) in workspaces.enumerated() {
            model.desks[index].layout = workspace.arrangement.id
            model.desks[index].ratio = workspace.ratio
        }
        return model
    }

    mutating func capture(_ model: Engine) {
        gap = model.session.gap
        margin = model.session.margin
        smart = model.session.smart
        soloWidth = model.session.solo
        for (index, desk) in model.desks.prefix(workspaces.count).enumerated() {
            workspaces[index].layout = Arrangement(rawValue: desk.layout)?.name ?? "tall"
            workspaces[index].ratio = desk.ratio
        }
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self) + Data([10])
    }
}

extension DeskSettings {
    init(reading input: inout EngineReader) throws {
        self.init(name: "", layout: "", ratio: 0)
        try input.object(3) { name, value in
            switch name {
            case "name": self.name = try value.string()
            case "layout": layout = try value.string()
            case "ratio": ratio = try value.integer()
            default: return false
            }
            return true
        }
    }
}

extension KeyOverride {
    init(reading input: inout EngineReader) throws {
        self.init(command: "", keys: "")
        try input.object(2) { name, value in
            switch name {
            case "command": command = try value.string()
            case "keys": keys = try value.string()
            default: return false
            }
            return true
        }
    }
}

extension AppRule {
    init(reading input: inout EngineReader) throws {
        self.init(bundleID: "", behavior: .tile, workspace: nil)
        // The engine writes the workspace as null when a rule has none.
        try input.object(4) { name, value in
            switch name {
            case "bundleID": bundleID = try value.string()
            case "behavior":
                guard let choice = Behavior(rawValue: try value.string()) else { throw value.malformed() }
                behavior = choice
            case "workspace": workspace = try value.optional { try $0.integer() }
            case "shortcuts": shortcuts = try value.bool()
            default: return false
            }
            return true
        }
    }
}

extension Preferences {
    init(reading input: inout EngineReader) throws {
        var version = 0
        var gap: Int64 = 0
        var margin: Int64 = 0
        var smart = false
        var soloWidth: UInt16 = 0
        var focusFollowsMouse = false
        var swipeFingers = 0
        var workspaceIndicator = false
        var floatNewWindows = false
        var peekWorkspaces = false
        var restoreDisplays = false
        var displays: [DisplaySplit] = []
        var modifier = ""
        var workspaces: [DeskSettings] = []
        var rules: [AppRule] = []
        var bindings: [KeyOverride] = []
        try input.object(16) { name, value in
            switch name {
            case "version": version = try value.integer()
            case "gap": gap = try value.integer()
            case "margin": margin = try value.integer()
            case "smart": smart = try value.bool()
            case "soloWidth": soloWidth = try value.integer()
            case "focusFollowsMouse": focusFollowsMouse = try value.bool()
            case "swipeFingers": swipeFingers = try value.integer()
            case "workspaceIndicator": workspaceIndicator = try value.bool()
            case "floatNewWindows": floatNewWindows = try value.bool()
            case "peekWorkspaces": peekWorkspaces = try value.bool()
            case "restoreDisplays": restoreDisplays = try value.bool()
            case "displays": displays = try value.array { try DisplaySplit(reading: &$0) }
            case "modifier": modifier = try value.string()
            case "workspaces": workspaces = try value.array { try DeskSettings(reading: &$0) }
            case "rules": rules = try value.array { try AppRule(reading: &$0) }
            case "bindings": bindings = try value.array { try KeyOverride(reading: &$0) }
            default: return false
            }
            return true
        }
        self.init(
            version: version, gap: gap, margin: margin, smart: smart, soloWidth: soloWidth,
            focusFollowsMouse: focusFollowsMouse, swipeFingers: swipeFingers,
            workspaceIndicator: workspaceIndicator, floatNewWindows: floatNewWindows,
            peekWorkspaces: peekWorkspaces, restoreDisplays: restoreDisplays, displays: displays,
            modifier: modifier,
            workspaces: workspaces, rules: rules,
            bindings: bindings)
    }
}

struct ResolvedSettings: Equatable, Sendable {
    let config: Preferences
    let shortcuts: [Shortcut]

    static func parse(_ data: Data) throws -> Self {
        guard data.count <= 131_072 else { throw SettingsError("Settings exceed 128 KiB.") }
        return try data.withUnsafeBytes { input in
            try EngineReader.call(
                capacity: 262_144, failure: SettingsError("The settings could not be loaded."),
                { rt_preferences(input.bindMemory(to: UInt8.self).baseAddress, input.count, $0, $1) },
                read: { try Self(reading: &$0) })
        }
    }

    static func defaults() throws -> Self { try parse(Data("{}".utf8)) }
}

extension ResolvedSettings {
    init(reading input: inout EngineReader) throws {
        var config: Preferences?
        var shortcuts: [Shortcut] = []
        try input.object(2) { name, value in
            switch name {
            case "config": config = try Preferences(reading: &value)
            case "shortcuts": shortcuts = try value.array(expected: 62) { try Shortcut(reading: &$0) }
            default: return false
            }
            return true
        }
        guard let config else { throw SettingsError("The settings could not be loaded.") }
        self.init(config: config, shortcuts: shortcuts)
    }
}

struct SettingsError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct SettingsStore {
    let directory: URL
    var url: URL { directory.appendingPathComponent("config.json") }

    static var standard: Self {
        Self(
            directory: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                ".config/\(BuildInfo.directory)")
        )
    }

    static var support: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/\(BuildInfo.name)")
    }

    /// Compare the original bytes as well as the decoded settings. An
    /// external editor can write valid values while a slider save is pending.
    struct Revision: Equatable {
        var data: Data?

        func resolve() throws -> ResolvedSettings {
            if let data { return try ResolvedSettings.parse(data) }
            return try .defaults()
        }
    }

    enum WriteError: LocalizedError {
        case changed
        var errorDescription: String? { "Settings changed on disk. Reload to use the saved file." }
    }

    func read() throws -> Revision {
        guard FileManager.default.fileExists(atPath: url.path) else { return Revision() }
        let target = url.resolvingSymlinksInPath()
        guard try target.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw SettingsError("The configuration must be a regular file.")
        }
        let file = try FileHandle(forReadingFrom: target)
        defer { try? file.close() }
        return Revision(data: try file.read(upToCount: 131_073) ?? Data())
    }

    func load() throws -> ResolvedSettings { try read().resolve() }

    @discardableResult func save(_ config: Preferences) throws -> ResolvedSettings {
        try write(config, replacing: read()).settings
    }

    func write(_ config: Preferences, replacing revision: Revision) throws
        -> (settings: ResolvedSettings, revision: Revision)
    {
        let data = try config.encoded()
        let next = try ResolvedSettings.parse(data)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let target = url.resolvingSymlinksInPath()
        guard try read() == revision else { throw WriteError.changed }
        try data.write(to: target, options: .atomic)
        return (next, Revision(data: data))
    }
}
