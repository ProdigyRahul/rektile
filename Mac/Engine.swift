import Foundation
import RaktileBlood

typealias Tile = raktile_Client
typealias WorkArea = raktile_Screen
typealias Frame = raktile_Rect
typealias ObservedWindow = raktile_Observation
typealias Workspace = raktile_Desk

enum Arrangement: UInt64, CaseIterable, Codable, Identifiable, Sendable {
    case tall, wide, columns, rows, grid, split, accordion

    var id: UInt64 { rawValue }
    var name: String { String(describing: self) }
    var title: String { name.capitalized }

    var hint: String {
        switch self {
        case .tall: "One large window on the left"
        case .wide: "One large window on top"
        case .columns: "Side by side"
        case .rows: "Top to bottom"
        case .grid: "An even grid that fills the display"
        case .split: "Split the focused tile when a window opens"
        case .accordion: "Overlapping windows with visible edges"
        }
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
    var session = raktile_Session(current: 1, previous: 1, gap: 10, margin: 12, smart: false, serial: 0)
    var desks = Array(
        repeating: Workspace(layout: 0, ratio: 56, focused: 0, zoomed: 0, next_axis: 0, effective: 0), count: 9)
    private(set) var screens: [WorkArea] = []
    private(set) var tiles: [Tile] = []

    var page: UInt64 { session.current }
    var workspace: Workspace { desks[Int(page) - 1] }
    var selected: UInt64 { workspace.focused }
    var arrangement: Arrangement { Arrangement(rawValue: workspace.layout) ?? .tall }
    var effective: Arrangement { Arrangement(rawValue: workspace.effective) ?? arrangement }
    var currentScreen: WorkArea? { screens.first { $0.page == page } }
    var visibleTiles: [Tile] { tiles.filter { $0.page == page && !$0.sleeping } }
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
        next.screens = areas.map { area in
            var copy = area
            copy.page = screens.first(where: { $0.id == area.id })?.page ?? 0
            return copy
        }
        try next.step(observations: observations, active: active, command: [])
        self = next
    }

    mutating func execute(_ command: String) throws {
        guard !command.isEmpty else { throw EngineError.invalidCommand }
        var next = self
        try next.step(observations: [], active: 0, command: Array(command.utf8))
        self = next
    }

    private mutating func step(observations: [ObservedWindow], active: UInt64, command: [UInt8]) throws {
        let count = tiles.count
        let capacity = max(count, observations.count)
        guard capacity <= 1024 else { throw EngineError.capacity }
        tiles.append(contentsOf: repeatElement(Tile(), count: capacity - count))
        let screenCount = screens.count
        let workspaceCount = desks.count
        let status = rt_step(
            &session, &desks, workspaceCount, &screens, screenCount, &tiles, capacity, UInt64(count),
            observations, observations.count, active, command, command.count)
        let trap = blood_last_trap_code()
        guard trap == 0 else { throw EngineError.trap(trap) }
        switch status {
        case -2: throw EngineError.invalidCommand
        case -3: throw EngineError.unavailable
        case -4: throw EngineError.capacity
        case 1...Int64(capacity + 1): tiles.removeLast(capacity + 1 - Int(status))
        default: throw EngineError.invalidState
        }
    }
}
