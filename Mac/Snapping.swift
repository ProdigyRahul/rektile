import Foundation
import RektileBlood

struct SnapPreferences: Codable, Sendable, Equatable {
    var width: UInt32 = 1680
    var height: UInt32 = 1050
    var step: UInt32 = 30
    var percent: UInt32 = 90
    var once = false
    var allowLinks: Bool?
    var screenGap: UInt32?
    var stageInset: Int16?
    var crossDisplay: Bool?
    var sameSizeStack: Bool?
    var rowLimit: UInt8?
    var columnLimit: UInt8?
    var gap: UInt32 = 0
    var bindings: [String: [KeyOverride]] = [:]

    var options: rektile_SnapOptions {
        .init(
            width: width, height: height, step: UInt16(clamping: step), percent: UInt8(clamping: percent),
            once: once,
            cross: crossDisplay == true, same_size: sameSizeStack == true, row_limit: rowLimit ?? 3,
            column_limit: columnLimit ?? 3, stage: stageInset ?? 0)
    }

    func validate() throws {
        guard (1...100_000).contains(width), (1...100_000).contains(height),
            (1...1000).contains(step), (1...100).contains(percent), gap <= 64, (screenGap ?? 0) <= 64,
            (-512...512).contains(stageInset ?? 0), (1...16).contains(rowLimit ?? 3),
            (1...16).contains(columnLimit ?? 3)
        else {
            throw SettingsError("These snapping dimensions are out of range.")
        }
    }
}

extension InputProfile {
    var snapping: SnapPreferences { snap ?? .init() }
    var snapPreset: String {
        if keymap == .spectacle { return "spectacle" }
        return keymap.manual || rectangle ? "rectangle" : "off"
    }
    var overrides: [KeyOverride] { snapping.bindings[snapPreset] ?? [] }
    var includesSnapKeys: Bool { keymap.manual || rectangle || !overrides.isEmpty }

    func applyProfileOptions(to value: inout Engine) {
        value.policy.manual = keymap.manual
        value.policy.dwindle = keymap == .omarchy
        value.policy.snap = snapping.options
        if keymap.manual {
            value.session.gap = Int64(snapping.gap)
            value.session.margin = Int64(snapping.screenGap ?? snapping.gap)
            value.session.smart = false
        }
    }
}

struct SnapLayer: Decodable, Equatable {
    private let resolved: [Shortcut]?
    let skipped: [String]
    private enum CodingKeys: String, CodingKey {
        case resolved = "items"
        case skipped
    }

    init(items: [Shortcut]?, skipped: [String]) {
        self.resolved = items
        self.skipped = skipped
    }

    // Without bindings or plans, only the palette, grid and settings
    // need the stock catalog. Share its immutable value on first use.
    private static let unbound: [Shortcut] = {
        (try? build(InputProfile(), against: []).resolved) ?? []
    }()
    var items: [Shortcut] { resolved ?? Self.unbound }
    var isDeferred: Bool { resolved == nil }

    private static let catalog: [UInt8] = {
        guard let url = try? AppResource.url("Rectangle", "json"), let data = try? Data(contentsOf: url)
        else { return [] }
        return Array(data)
    }()

    private struct Request: Encodable {
        let preset: String
        let occupied: [String]
        let custom: [KeyOverride]
        let plans: [WindowPlan]
    }

    static func resolve(_ input: InputProfile, against base: [Shortcut]) throws -> Self {
        try input.snapping.validate()
        if !input.includesSnapKeys && (input.plans ?? []).isEmpty {
            return SnapLayer(items: nil, skipped: [])
        }
        return try build(input, against: base)
    }

    private static func build(_ input: InputProfile, against base: [Shortcut]) throws -> Self {
        let occupied =
            input.keymap.manual ? [] : base.filter { $0.mode == "main" && $0.keys != "off" }.map(\.keys)
        let request = Request(
            preset: input.snapPreset, occupied: occupied, custom: input.overrides, plans: input.plans ?? [])
        let bytes = Array(try JSONEncoder().encode(request))
        var output = [UInt8](repeating: 0, count: 65_536)
        let capacity = output.count
        let n = rt_snap_bindings(bytes, bytes.count, catalog, catalog.count, &output, capacity)
        let trap = blood_last_trap_code()
        guard trap == 0 else { throw EngineError.trap(trap) }
        guard n != 0, n >= -capacity, n <= capacity else {
            throw SettingsError("Couldn’t load window actions.")
        }
        if n < 0 { throw SettingsError(String(decoding: output.prefix(Int(-n)), as: UTF8.self)) }
        let layer = try JSONDecoder().decode(Self.self, from: Data(output.prefix(Int(n))))
        guard let bindings = layer.resolved, bindings.allSatisfy({ $0.keys == "off" || Chord($0.keys) != nil })
        else {
            throw SettingsError("This shortcut needs an unsupported key.")
        }
        return layer
    }
}

extension Controller {
    var primaryShortcuts: [Shortcut] {
        input.keymap.manual ? [] : (aero?.shortcuts ?? settings.shortcuts)
    }

    func changeSnapping(_ change: (inout InputProfile) -> Void) throws {
        var choice = input
        change(&choice)
        let layer = try SnapLayer.resolve(choice, against: primaryShortcuts)
        if persistent { inputRevision = try store.saveProfile(choice, replacing: inputRevision) }
        let needsPointerUpdate = input.gestures != choice.gestures
        input = choice
        if needsPointerUpdate { gestures.configure(self) }
        snapLayer = layer
        choice.applyProfileOptions(to: &engine)
        registerShortcuts()
        onChange?()
    }

    func assignSnap(_ action: Shortcut, keys: String?) throws {
        if let keys, keys != "off", primaryShortcuts.contains(where: { $0.mode == "main" && $0.keys == keys }) {
            throw SettingsError("Your active keymap already uses this shortcut.")
        }
        try changeSnapping { choice in
            var preferences = choice.snapping
            var bindings = choice.overrides.filter { $0.command != action.command }
            if let keys { bindings.append(.init(command: action.command, keys: keys)) }
            preferences.bindings[choice.snapPreset] = bindings
            choice.snap = preferences
        }
    }
}
