import CoreGraphics
import Foundation
import RektileBlood

typealias Tile = rektile_Client
typealias WorkArea = rektile_Screen
typealias Frame = rektile_Rect
typealias ObservedWindow = rektile_Observation
typealias Workspace = rektile_Desk

enum Arrangement: UInt64, CaseIterable, Codable, Identifiable, Sendable {
    case tall, wide
    // The engine uses 7 for a vertical accordion.
    case center = 8
    case columns = 2
    case rows, grid, split, accordion

    var id: UInt64 { rawValue }
    var name: String { String(describing: self) }
    var title: String { name.capitalized }

    var hint: String {
        switch self {
        case .tall: "One large window on the left"
        case .wide: "One large window on top"
        case .center: "One large window in the middle"
        case .columns: "Side by side"
        case .rows: "Top to bottom"
        case .grid: "An even grid that fills the display"
        case .split: "Split the focused tile when a window opens"
        case .accordion: "Overlapping windows with visible edges"
        }
    }
}

extension WorkArea {
    init(id: UInt64, area: Frame, page: UInt64) {
        self.init(gaps: .inherited, id: id, area: area, page: page)
    }
}

extension ObservedWindow {
    /// A window that was already open and that no rule is about.
    init(
        id: UInt64, frame: Frame, route: UInt64, app: UInt32, floating: Bool, sleeping: Bool, min_width: Int32,
        min_height: Int32
    ) {
        self.init(
            id: id, frame: frame, route: route, app: app, floating: floating, sleeping: sleeping, opened: false,
            ruled: false, min_width: min_width, min_height: min_height)
    }
}

extension rektile_MonitorGaps {
    static var inherited: Self {
        .init(horizontal: -1, vertical: -1, left: -1, top: -1, right: -1, bottom: -1)
    }
}

extension Frame {
    init(_ rect: CGRect) {
        self.init(
            x: Int64(rect.minX.rounded()), y: Int64(rect.minY.rounded()),
            w: Int64(rect.width.rounded()), h: Int64(rect.height.rounded()))
    }

    var rect: CGRect { .init(x: Int(x), y: Int(y), width: Int(w), height: Int(h)) }
}

extension CGRect {
    func approximatelyEquals(_ other: CGRect, tolerance: CGFloat = 1) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}

extension Array where Element: BitwiseCopyable {
    /// Compare raw records. A difference in padding only misses a chance
    /// to share, and never makes two different tables look the same.
    fileprivate mutating func share(_ other: Self) {
        guard count == other.count else { return }
        let same = withUnsafeBytes { left in
            other.withUnsafeBytes { right in
                left.isEmpty || memcmp(left.baseAddress!, right.baseAddress!, left.count) == 0
            }
        }
        if same { self = other }
    }

    func matches(_ other: Self) -> Bool {
        count == other.count
            && withUnsafeBytes { left in
                other.withUnsafeBytes {
                    left.isEmpty || memcmp(left.baseAddress!, $0.baseAddress!, left.count) == 0
                }
            }
    }
}

enum EngineError: LocalizedError, Equatable {
    case invalidState, invalidCommand, unavailable, capacity
    case trap(Int32)

    var errorDescription: String? {
        switch self {
        case .invalidState: "The window or display list is invalid. Try refreshing the layout."
        case .invalidCommand: "Unknown command or argument."
        case .unavailable: "That action isn’t available for this selection."
        case .capacity: "There are too many windows to arrange."
        case .trap(let code): "The layout engine stopped this change (\(code))."
        }
    }
}

/// Swift owns the storage, Blood owns the policy. Copies are cheap until
/// mutated. Keep the old value for undo and discard a failed transaction.
struct Engine {
    var session = rektile_Session(
        current: 1, previous: 1, gap: 10, margin: 12, smart: false, pending: 0, solo: 0, branches: 0,
        serial: 0, last_window: 0, last_page: 0)
    var policy = rektile_Policy(
        aero: false, manual: false, dwindle: false, float_new: false, snap: .init(), normalize: true,
        opposite: true, tab_bar: 0, padding: 30,
        vertical: -1,
        top: -1, right: -1, bottom: -1, primary: 0, builtin: 0)
    private(set) var names = (1...9).map(String.init) {
        didSet { pageLabels = Array(names.joined(separator: "\n").utf8) }
    }
    private var pageLabels: [UInt8] = []
    private var gapRules: [AeroProfile.GapOverride] = []
    private var monitorGaps: [UInt64: rektile_MonitorGaps] = [:]
    private var monitorLabels: [UInt8] = []
    /// The workspace each disconnected display was showing.
    private var lastPages: [UInt64: UInt64] = [:]
    private(set) var groups: [rektile_Branch] = []
    var pages: [UInt64] { names.indices.map { UInt64($0 + 1) } }
    func key(_ page: UInt64) -> String {
        guard page > 0 && page <= UInt64(names.count) else { return String(page) }
        return names[Int(page) - 1]
    }

    static func emptyDesk(layout: UInt64 = 0, automatic: Bool = false) -> Workspace {
        Workspace(
            layout: layout, ratio: 56, focused: 0, zoomed: 0, next_axis: 0, effective: layout,
            owner: 0, pinned: false, automatic: automatic, no_outer: false, scrolling: false,
            unplugged: false, columns: 2, start: 0)
    }
    mutating func configure(_ profile: AeroProfile) {
        names = profile.names
        gapRules = profile.overrides
        session.gap = profile.inner
        session.margin = profile.left
        session.smart = false
        policy = rektile_Policy(
            aero: true, manual: false, dwindle: false, float_new: false, snap: .init(),
            normalize: profile.flatten,
            opposite: profile.opposite,
            tab_bar: policy.tab_bar,
            padding: profile.padding,
            vertical: Int64(profile.vertical) == profile.inner ? -1 : profile.vertical,
            top: Int64(profile.top) == profile.left ? -1 : profile.top,
            right: Int64(profile.right) == profile.left ? -1 : profile.right,
            bottom: Int64(profile.bottom) == profile.left ? -1 : profile.bottom, primary: 0, builtin: 0)
        let layout: UInt64 = (profile.root == "accordion" ? 6 : 2) + (profile.orientation == "vertical" ? 1 : 0)
        desks = Array(
            repeating: Self.emptyDesk(layout: layout, automatic: profile.orientation == "auto"),
            count: names.count)
    }

    /// Keep the entire existing workspace tree for key-only config reloads.
    /// Dynamic names may follow the configured names in the active session.
    mutating func refreshPolicy(_ profile: AeroProfile) {
        var standard = Engine()
        standard.configure(profile)
        let primary = policy.primary
        let builtin = policy.builtin
        gapRules = standard.gapRules
        policy = standard.policy
        policy.primary = primary
        policy.builtin = builtin
        session.margin = standard.session.margin
        session.gap = standard.session.gap
        session.smart = standard.session.smart
    }

    mutating func assign(_ displays: [Display], pins: [AeroProfile.Pin]) {
        let ordered = displays.sortedForTiling
        let namesForScreens = ordered.map { $0.name.replacingOccurrences(of: "\n", with: " ") }
        monitorLabels = Array(namesForScreens.joined(separator: "\n").utf8)
        if !gapRules.isEmpty {
            monitorGaps.removeAll(keepingCapacity: true)
            for display in ordered {
                var local = rektile_MonitorGaps.inherited
                for rule in gapRules where displays.matches(display, pattern: rule.monitor) {
                    switch rule.key {
                    case "horizontal" where local.horizontal < 0: local.horizontal = rule.value
                    case "vertical" where local.vertical < 0: local.vertical = rule.value
                    case "left" where local.left < 0: local.left = rule.value
                    case "right" where local.right < 0: local.right = rule.value
                    case "top" where local.top < 0: local.top = rule.value
                    case "bottom" where local.bottom < 0: local.bottom = rule.value
                    default: break
                    }
                }
                monitorGaps[display.id] = local
            }
        }
        policy.primary = displays.first?.id ?? 0
        policy.builtin = displays.first(where: { $0.builtIn })?.id ?? 0
        for index in desks.indices {
            if desks[index].pinned || !displays.contains(where: { $0.id == desks[index].owner }) {
                desks[index].owner = 0
                desks[index].pinned = false
            }
        }
        for pin in pins {
            guard let index = names.firstIndex(of: pin.workspace),
                let target = displays.resolve(pin.patterns)
            else { continue }
            desks[index].owner = target.id
            desks[index].pinned = true
        }
        let assigned = Set(desks.filter(\.pinned).map(\.owner))
        let needed = max(0, ordered.count - assigned.count - desks.filter { !$0.pinned }.count)
        if needed > 0 {
            for n in 1...128 where !names.contains(String(n)) {
                if names.count >= 128 || desks.filter({ !$0.pinned }).count >= ordered.count - assigned.count {
                    break
                }
                names.append(String(n))
                desks.append(Self.emptyDesk(layout: 2, automatic: true))
            }
        }
    }
    var desks = Array(
        repeating: Engine.emptyDesk(), count: 9)
    private(set) var screens: [WorkArea] = []
    private(set) var tiles: [Tile] = []

    var page: UInt64 { session.current }
    var workspace: Workspace { desks[Int(page) - 1] }
    var selected: UInt64 { workspace.focused }
    var arrangement: Arrangement { arrangement(for: page) }
    var effective: Arrangement { Arrangement(rawValue: workspace.effective) ?? arrangement }
    /// As scripts know it.
    var layoutName: String { workspace.scrolling ? "scrolling" : arrangement.name }
    func arrangement(for page: UInt64) -> Arrangement {
        guard page > 0 && page <= desks.count else { return .tall }
        let layout = desks[Int(page) - 1].layout
        return layout == 7 ? .accordion : Arrangement(rawValue: layout) ?? .tall
    }

    var currentScreen: WorkArea? { screens.first { $0.page == page } }
    var visibleTiles: [Tile] { tiles.filter { $0.page == page && !$0.sleeping && !$0.state.concealed } }
    var visiblePages: Set<UInt64> { Set(screens.map(\.page)) }
    var selectedTile: Tile? { tiles.first { $0.id == selected } }

    static func accepts(_ command: String) -> Bool {
        let data = Array(command.utf8)
        return rt_validate(data, data.count) && blood_last_trap_code() == 0
    }

    mutating func observe(
        _ observations: [ObservedWindow], areas: [WorkArea], active: UInt64 = 0
    ) throws {
        var next = self
        for screen in screens where !areas.contains(where: { $0.id == screen.id }) {
            next.lastPages[screen.id] = screen.page
            next.desks[Int(screen.page) - 1].unplugged = true
        }
        next.screens = areas.map { area in
            var copy = area
            if let local = monitorGaps[area.id] { copy.gaps = local }
            if let current = screens.first(where: { $0.id == area.id }) {
                copy.page = current.page
            } else if let page = next.lastPages.removeValue(forKey: area.id),
                !screens.contains(where: { $0.page == page })
            {
                copy.page = page
            } else {
                copy.page = 0
            }
            return copy
        }
        try next.step(observations: observations, active: active, command: [])
        commit(next)
    }

    mutating func execute(_ command: String) throws {
        guard !command.isEmpty else { throw EngineError.invalidCommand }
        var next = self
        let bytes = Array(command.utf8)
        do {
            try next.step(observations: [], active: 0, command: bytes)
        } catch EngineError.unavailable where policy.aero {
            // Only query for a dynamic destination if the ordinary
            // transaction couldn't resolve it. Never reuse failed storage.
            var nameBytes = [UInt8](repeating: 0, count: 96)
            let n = rt_destination(bytes, bytes.count, &nameBytes, 96)
            guard blood_last_trap_code() == 0, n <= nameBytes.count else { throw EngineError.invalidCommand }
            guard n > 0 else { throw EngineError.unavailable }
            let name = String(decoding: nameBytes.prefix(Int(n)), as: UTF8.self)
            guard !names.contains(name) else { throw EngineError.unavailable }
            guard names.count < 128 else { throw EngineError.capacity }
            next = self
            next.names.append(name)
            next.desks.append(Self.emptyDesk(layout: 2, automatic: true))
            try next.step(observations: [], active: 0, command: bytes)
        }
        commit(next)
    }

    mutating func reserve(_ windows: [Tile], branches: [rektile_Branch], serial: UInt64) {
        tiles = windows
        groups = branches
        session.branches = UInt32(branches.count)
        session.serial = max(session.serial, serial)
    }

    /// `displays` has the current number of each display that `saved` used.
    mutating func take(_ saved: Engine, displays: [UInt64: UInt64]) {
        for (index, desk) in saved.desks.enumerated() where desks.indices.contains(index) {
            desks[index] = desk
            desks[index].owner = displays[desk.owner] ?? desk.owner
        }
        tiles = saved.tiles
        groups = saved.groups
        session.current = saved.session.current
        session.last_window = saved.session.last_window
        session.last_page = saved.session.last_page
        session.branches = saved.session.branches
        session.serial = max(session.serial, saved.session.serial)
        for screen in screens { lastPages[screen.id] = screen.page }
        screens = saved.screens.map { screen in
            var screen = screen
            screen.id = displays[screen.id] ?? screen.id
            lastPages[screen.id] = nil
            return screen
        }
    }

    /// Returns the page of a workspace, and adds one that a command created
    /// in the earlier session.
    mutating func page(named name: String, adding: Bool) -> UInt64? {
        if let index = names.firstIndex(of: name) { return UInt64(index + 1) }
        guard adding, names.count < 128, (1...96).contains(name.utf8.count) else { return nil }
        names.append(name)
        desks.append(Self.emptyDesk(layout: 2, automatic: true))
        return UInt64(names.count)
    }

    /// Whether every window kept its place, for work that only follows a change.
    func arranges(like other: Engine) -> Bool {
        session.current == other.session.current && groups.matches(other.groups)
            && rt_same_windows(tiles, tiles.count, other.tiles, other.tiles.count)
            && rt_same_desks(desks, desks.count, other.desks, other.desks.count)
            && rt_same_screens(screens, screens.count, other.screens, other.screens.count)
    }

    /// Whether a scan changed anything. It never touches the other parts of
    /// the policy or the gap rules, which only follow the settings.
    func changed(since other: Engine) -> Bool {
        let samePolicy =
            policy.primary == other.policy.primary && policy.builtin == other.policy.builtin
            && policy.float_new == other.policy.float_new
        let sameGaps =
            monitorGaps.keys == other.monitorGaps.keys
            && monitorGaps.allSatisfy { id, gaps in other.monitorGaps[id].map { [gaps].matches([$0]) } == true }
        return !arranges(like: other) || ![session].matches([other.session]) || !samePolicy || !sameGaps
            || names != other.names || monitorLabels != other.monitorLabels || lastPages != other.lastPages
    }

    /// macOS moves the windows of a display that was unplugged. A floating
    /// window that was hidden returns to its own place, not to that one.
    func keepingHiddenFloats(_ seen: [ObservedWindow]) -> [ObservedWindow] {
        let visible = visiblePages
        let homes = Dictionary(
            tiles.filter { $0.floating && !visible.contains($0.page) }.map { ($0.id, $0.home) },
            uniquingKeysWith: { $1 })
        guard !homes.isEmpty else { return seen }
        return seen.map { window in
            var window = window
            if let home = homes[window.id] { window.frame = home }
            return window
        }
    }

    mutating func remember(_ page: UInt64?, on display: UInt64) { lastPages[display] = page }

    mutating func setHome(_ frame: CGRect, of id: UInt64) {
        guard let index = tiles.firstIndex(where: { $0.id == id }) else { return }
        tiles[index].home = Frame(frame)
    }

    /// A step rewrites every table, but undo keeps up to 40 whole values.
    /// Share the previous storage of any table that came back unchanged.
    private mutating func commit(_ next: Engine) {
        let prior = self
        self = next
        desks.share(prior.desks)
        screens.share(prior.screens)
        tiles.share(prior.tiles)
        groups.share(prior.groups)
    }

    private mutating func step(observations: [ObservedWindow], active: UInt64, command: [UInt8]) throws {
        let count = tiles.count
        let capacity = max(count, observations.count)
        guard capacity <= 1024 else { throw EngineError.capacity }
        tiles.append(contentsOf: repeatElement(Tile(), count: capacity - count))
        let screenCount = screens.count
        let workspaceCount = desks.count
        let isBulk =
            policy.dwindle && (!observations.isEmpty || command.starts(with: "move-app-to-workspace".utf8))
        let groupCapacity = min(1024, groups.count + (isBulk ? max(1, capacity) : 1))
        groups.append(contentsOf: repeatElement(rektile_Branch(), count: groupCapacity - groups.count))
        let status = rt_step(
            &session, &desks, workspaceCount, &screens, screenCount, &tiles, capacity, UInt64(count),
            observations, observations.count, active, command, command.count,
            &policy, &groups, groupCapacity, pageLabels, pageLabels.count, monitorLabels, monitorLabels.count)
        let trap = blood_last_trap_code()
        guard trap == 0 else { throw EngineError.trap(trap) }
        switch status {
        case -2: throw EngineError.invalidCommand
        case -3: throw EngineError.unavailable
        case -4: throw EngineError.capacity
        case 1...Int64(capacity + 1):
            tiles.removeLast(capacity + 1 - Int(status))
            groups.removeLast(groupCapacity - Int(session.branches))
        default: throw EngineError.invalidState
        }
    }
}
