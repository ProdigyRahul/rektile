import Foundation
import RektileBlood

struct DeskSettings: Codable, Equatable, Sendable {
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

struct Shortcut: Decodable, Identifiable, Equatable, Sendable {
    let command: String
    let title: String
    let group: String
    let keys: String
    var mode = "main"
    var then: [String] = []
    var id: String { mode + "/" + command + "/" + keys }
    var sequence: [String] { [command] + then }
}

struct Preferences: Codable, Equatable, Sendable {
    let version: Int
    var gap: Int64
    var margin: Int64
    var smart: Bool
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

struct ResolvedSettings: Decodable, Equatable, Sendable {
    let config: Preferences
    let shortcuts: [Shortcut]

    static func parse(_ data: Data) throws -> Self {
        guard data.count <= 131_072 else { throw SettingsError("Settings exceed 128 KiB.") }
        let size = 262_144
        let output = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: size)
        defer { output.deallocate() }
        let status = data.withUnsafeBytes {
            rt_preferences($0.bindMemory(to: UInt8.self).baseAddress, $0.count, output.baseAddress, size)
        }
        let trap = blood_last_trap_code()
        guard trap == 0 else { throw EngineError.trap(trap) }
        guard status != 0, status >= -size, status <= size else {
            throw SettingsError("The settings could not be loaded.")
        }
        if status < 0 { throw SettingsError(String(decoding: output.prefix(Int(-status)), as: UTF8.self)) }
        return try JSONDecoder().decode(Self.self, from: Data(output.prefix(Int(status))))
    }

    static func defaults() throws -> Self { try parse(Data("{}".utf8)) }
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
