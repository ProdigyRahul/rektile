import Foundation

/// A full, isolated desktop used for onboarding, safe experimentation and
/// repeatable UI tests. It uses the very same Blood engine as live mode.
struct PreviewDesktop {
    static let display = Display(
        id: 1, name: "Preview display",
        bounds: CGRect(x: 0, y: 0, width: 1600, height: 900),
        usable: CGRect(x: 0, y: 0, width: 1600, height: 900))
    private static let apps = [
        ("Safari", "com.apple.Safari"), ("Terminal", "com.apple.Terminal"), ("Notes", "com.apple.Notes"),
        ("Mail", "com.apple.mail"), ("Calendar", "com.apple.iCal"), ("Finder", "com.apple.finder"),
        ("Music", "com.apple.Music"), ("Preview", "com.apple.Preview"), ("Maps", "com.apple.Maps"),
        ("Reminders", "com.apple.reminders"), ("Photos", "com.apple.Photos"),
        ("TextEdit", "com.apple.TextEdit"),
    ]
    /// One window of every sample app.
    static var labels: [WindowLabel] {
        apps.enumerated().map { i, app in
            WindowLabel(id: UInt64(i + 1), name: app.0, bundleID: app.1, pid: 0)
        }
    }
    private(set) var windows = Inventory()
    private var nextID: UInt64 = 1
    private var started = false

    init(populated: Bool = true) {
        guard populated else { return }
        for page: UInt64 in [1, 1, 1, 2, 2, 3, 3, 4] { add(to: page) }
        windows.active = 1
        started = true
    }

    mutating func add(to page: UInt64) {
        let id = nextID
        nextID += 1
        let app = Self.apps[Int(id - 1) % Self.apps.count]
        let offset = Int64(id % 6) * 24
        windows.labels[id] = WindowLabel(id: id, name: app.0, bundleID: app.1, pid: 0)
        windows.seen.append(
            ObservedWindow(
                id: id, frame: Frame(x: 160 + offset, y: 124 + offset, w: 840, h: 536),
                route: page, app: UInt32(id), floating: false, sleeping: false, opened: started, ruled: false,
                min_width: 0, min_height: 0))
        windows.active = id
    }

    mutating func minimize(_ id: UInt64) {
        guard let i = windows.seen.firstIndex(where: { $0.id == id }) else { return }
        windows.seen[i].sleeping = true
        windows.active = 0
    }

    mutating func remove(_ id: UInt64) {
        windows.seen.removeAll { $0.id == id }
        windows.labels[id] = nil
        windows.active = 0
    }
}

struct History {
    private var past: [Engine] = []
    private var future: [Engine] = []
    private let limit = 40

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func record(_ previous: Engine) {
        past.append(previous)
        if past.count > limit { past.removeFirst() }
        future.removeAll()
    }

    mutating func undo(_ current: Engine) -> Engine? {
        guard let previous = past.popLast() else { return nil }
        future.append(current)
        return previous
    }

    mutating func redo(_ current: Engine) -> Engine? {
        guard let next = future.popLast() else { return nil }
        past.append(current)
        return next
    }

    /// Whether undo still refers to the windows and displays that are there.
    static func survives(_ before: Engine, _ after: Engine) -> Bool {
        let sameScreens =
            before.screens.map(\.id) == after.screens.map(\.id)
            && before.screens.map { $0.area.rect } == after.screens.map { $0.area.rect }
        let sameWindows =
            before.tiles.map(\.id) == after.tiles.map(\.id)
            && before.tiles.map(\.sleeping) == after.tiles.map(\.sleeping)
        return sameScreens && sameWindows
    }
}
