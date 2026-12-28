import Foundation
import RaktileBlood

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
    var id: String { command }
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
        for (index, desk) in model.desks.enumerated() {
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
        var output = [UInt8](repeating: 0, count: 262_144)
        let size = output.count
        let bytes = [UInt8](data)
        let status = rt_preferences(bytes, bytes.count, &output, size)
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

    func load() throws -> ResolvedSettings {
        guard FileManager.default.fileExists(atPath: url.path) else { return try .defaults() }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try ResolvedSettings.parse(file.read(upToCount: 131_073) ?? Data())
    }

    @discardableResult func save(_ config: Preferences) throws -> ResolvedSettings {
        let data = try config.encoded()
        let next = try ResolvedSettings.parse(data)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        return next
    }
}
