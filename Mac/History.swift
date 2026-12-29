import Foundation

/// Earlier arrangements, and the ones that undo left behind.
struct History {
    /// The change that led to an arrangement.
    enum Change: ExpressibleByStringLiteral {
        case title(String)
        /// Its title is only looked up when someone looks at the history.
        case command(String)

        init(stringLiteral value: String) { self = .title(value) }
    }

    struct Step {
        let engine: Engine
        let change: Change
        let date: Date
    }

    private var past: [Step] = []
    private var future: [Step] = []
    private var change: Change = "Start"
    private var date = Date()
    static let limit = 40

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func record(_ previous: Engine, _ change: Change = "Change") {
        past.append(Step(engine: previous, change: self.change, date: date))
        if past.count > Self.limit { past.removeFirst() }
        future.removeAll()
        (self.change, date) = (change, Date())
    }

    mutating func undo(_ current: Engine) -> Engine? {
        guard let previous = past.popLast() else { return nil }
        future.append(Step(engine: current, change: change, date: date))
        (change, date) = (previous.change, previous.date)
        return previous.engine
    }

    mutating func redo(_ current: Engine) -> Engine? {
        guard let next = future.popLast() else { return nil }
        past.append(Step(engine: current, change: change, date: date))
        (change, date) = (next.change, next.date)
        return next.engine
    }

    /// Every arrangement from the oldest to the newest, and which one is `current`.
    func steps(around current: Engine) -> (steps: [Step], index: Int) {
        (past + [Step(engine: current, change: change, date: date)] + future.reversed(), past.count)
    }

    /// Whether undo still refers to the displays that are there.
    static func survives(_ before: Engine, _ after: Engine) -> Bool {
        before.screens.map(\.id) == after.screens.map(\.id)
            && before.screens.map { $0.area.rect } == after.screens.map { $0.area.rect }
    }
}

extension Engine {
    /// This arrangement with the windows that are open in `current`. One that
    /// has closed leaves its place, and a new one stays on its workspace.
    func adopting(windowsOf current: Engine) throws -> Engine {
        let state = { (engine: Engine) in
            Dictionary(engine.tiles.map { ($0.id, $0.sleeping) }, uniquingKeysWith: { first, _ in first })
        }
        guard state(self) != state(current) else { return self }
        let seen = current.tiles.map { tile in
            ObservedWindow(
                id: tile.id, frame: tile.floating ? tile.home : tile.frame, route: 0, app: tile.app,
                floating: tile.floating, sleeping: tile.sleeping, min_width: tile.min_width,
                min_height: tile.min_height)
        }
        var next = self
        try next.observe(placing(seen, from: current), areas: current.screens)
        return next
    }
}
