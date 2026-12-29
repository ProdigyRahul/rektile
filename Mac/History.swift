import Foundation

/// Earlier arrangements, and the ones that undo left behind.
struct History {
    struct Step {
        let engine: Engine
        /// The change that led to this arrangement.
        let title: String
        let date: Date
    }

    private var past: [Step] = []
    private var future: [Step] = []
    private var title = "Start"
    private var date = Date()
    static let limit = 40

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func record(_ previous: Engine, _ change: String = "Change") {
        past.append(Step(engine: previous, title: title, date: date))
        if past.count > Self.limit { past.removeFirst() }
        future.removeAll()
        (title, date) = (change, Date())
    }

    mutating func undo(_ current: Engine) -> Engine? {
        guard let previous = past.popLast() else { return nil }
        future.append(Step(engine: current, title: title, date: date))
        (title, date) = (previous.title, previous.date)
        return previous.engine
    }

    mutating func redo(_ current: Engine) -> Engine? {
        guard let next = future.popLast() else { return nil }
        past.append(Step(engine: current, title: title, date: date))
        (title, date) = (next.title, next.date)
        return next.engine
    }

    /// Every arrangement from the oldest to the newest, and which one is `current`.
    func steps(around current: Engine) -> (steps: [Step], index: Int) {
        (past + [Step(engine: current, title: title, date: date)] + future.reversed(), past.count)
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
