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
    var linked: Bool?
    /// Windows snapped side by side come forward together.
    var together: Bool?
    /// The zones for a drag with ⇧: the name of a set or the ID of a saved layout.
    var zones: String?
    var rowLimit: UInt8?
    var columnLimit: UInt8?
    var gap: UInt32 = 0
    var bindings: [String: [KeyOverride]] = [:]

    var options: rektile_SnapOptions {
        .init(
            width: width, height: height, step: UInt16(clamping: step), percent: UInt8(clamping: percent),
            once: once,
            cross: crossDisplay == true, same_size: sameSizeStack == true, linked: linked == true,
            row_limit: rowLimit ?? 3,
            column_limit: columnLimit ?? 3, stage: stageInset ?? 0)
    }

    func validate() throws {
        guard (1...100_000).contains(width), (1...100_000).contains(height),
            (1...1000).contains(step), (1...100).contains(percent), gap <= 64, (screenGap ?? 0) <= 64,
            (-512...512).contains(stageInset ?? 0), (1...16).contains(rowLimit ?? 3),
            (1...16).contains(columnLimit ?? 3), (zones ?? "").utf8.count <= 64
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
        value.policy.tab_bar = hidesTabs == true ? 0 : 28
        if keymap.manual {
            value.session.gap = Int64(snapping.gap)
            value.session.margin = Int64(snapping.screenGap ?? snapping.gap)
            value.session.smart = false
        }
    }
}

struct SnapLayer: Equatable {
    private let resolved: [Shortcut]?
    let skipped: [String]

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

    private struct Request: Encodable {
        let preset: String
        let occupied: [String]
        let custom: [KeyOverride]
        let plans: [WindowPlan]
        let apps: [AppKey]

        struct AppKey: Encodable { let bundle, name, keys: String }
    }

    init(reading input: inout EngineReader) throws {
        var items: [Shortcut] = []
        var skipped: [String] = []
        try input.object(2) { name, value in
            switch name {
            case "items": items = try value.array(expected: 152) { try Shortcut(reading: &$0) }
            case "skipped": skipped = try value.strings()
            default: return false
            }
            return true
        }
        self.init(items: items, skipped: skipped)
    }

    static func resolve(_ input: InputProfile, against base: [Shortcut]) throws -> Self {
        try input.snapping.validate()
        if !input.includesSnapKeys && (input.plans ?? []).isEmpty && (input.apps ?? []).isEmpty {
            return SnapLayer(items: nil, skipped: [])
        }
        return try build(input, against: base)
    }

    private static func build(_ input: InputProfile, against base: [Shortcut]) throws -> Self {
        let occupied =
            input.keymap.manual ? [] : base.filter { $0.mode == "main" && $0.keys != "off" }.map(\.keys)
        let request = Request(
            preset: input.snapPreset, occupied: occupied, custom: input.overrides, plans: input.plans ?? [],
            apps: (input.apps ?? []).map {
                .init(bundle: $0.bundleID, name: InstalledApplication.name(of: $0.bundleID), keys: $0.keys)
            })
        let bytes = Array(try JSONEncoder().encode(request))
        let layer = try EngineReader.call(
            capacity: 65_536, failure: SettingsError("Couldn’t load window actions."),
            { rt_snap_bindings(bytes, bytes.count, $0, $1) }, read: { try Self(reading: &$0) })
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
        let needsPointerUpdate = input.usesGestures != choice.usesGestures
        input = choice
        if needsPointerUpdate { gestures.configure(self) }
        snapLayer = layer
        choice.applyProfileOptions(to: &engine)
        registerShortcuts()
        onChange?()
    }

    func setShowsTabs(_ shown: Bool) throws {
        try changeSnapping { $0.hidesTabs = shown ? nil : true }
        try engine.execute("refresh-layout")
        revision &+= 1
        if isLive { apply(focus: false) }
        onChange?()
    }

    func assignSnap(_ action: Shortcut, keys: String?) throws {
        if let keys, keys != "off", primaryShortcuts.contains(where: { $0.mode == "main" && $0.keys == keys }) {
            throw SettingsError("Your active keymap already uses this shortcut.")
        }
        try changeSnapping { choice in
            if let bundle = action.application {
                guard let index = choice.apps?.firstIndex(where: { $0.bundleID == bundle }) else { return }
                choice.apps?[index].keys = keys ?? "off"
                return
            }
            var preferences = choice.snapping
            var bindings = choice.overrides.filter { $0.command != action.command }
            if let keys { bindings.append(.init(command: action.command, keys: keys)) }
            preferences.bindings[choice.snapPreset] = bindings
            choice.snap = preferences
        }
    }
}
