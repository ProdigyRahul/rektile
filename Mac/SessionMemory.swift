import CoreGraphics
import Foundation
import RektileBlood

/// Where every window was, so that a restart can put it back. This holds
/// bundle identifiers, process identities and geometry. It never holds
/// window titles.
struct SessionMemory: Codable, Equatable, Sendable {
    struct Window: Codable, Equatable, Sendable {
        var bundleID: String
        var pid: pid_t
        var launched: TimeInterval
        /// The frame that quitting gives back to the window.
        var original: CGRect
        var home: CGRect
        var page: UInt64
        var parent: UInt64
        var size: Int64
        var weight: Int64
        var cut: [Int64]
        var floating: Bool
        var layer: UInt8
        var pseudo: Bool
    }

    struct Branch: Codable, Equatable, Sendable {
        var id: UInt64
        var page: UInt64
        var parent: UInt64
        var style: UInt64
        var size: Int64
    }

    struct Desk: Codable, Equatable, Sendable {
        var name: String
        var layout: UInt64
        var ratio: Int64
        var automatic: Bool
        var scrolling: Bool
        var columns: UInt8
        var start: UInt16
    }

    struct Screen: Codable, Equatable, Sendable {
        var id: UInt64
        var page: UInt64
    }

    var version = 1
    var keymap: String
    var current: UInt64
    var serial: UInt64
    var desks: [Desk]
    var screens: [Screen]
    var branches: [Branch]
    var windows: [Window]

    init(
        engine: Engine, keymap: Keymap, labels: [UInt64: WindowLabel], originals: [UInt64: CGRect],
        launches: [pid_t: TimeInterval]
    ) {
        self.keymap = keymap.rawValue
        current = engine.page
        serial = engine.session.serial
        desks = zip(engine.names, engine.desks).map { name, desk in
            Desk(
                name: name, layout: desk.layout, ratio: desk.ratio, automatic: desk.automatic,
                scrolling: desk.scrolling, columns: desk.columns, start: desk.start)
        }
        screens = engine.screens.map { Screen(id: $0.id, page: $0.page) }
        branches = engine.groups.map {
            Branch(id: $0.id, page: $0.page, parent: $0.parent, style: $0.style, size: $0.size)
        }
        windows = engine.tiles.compactMap { tile in
            guard let label = labels[tile.id], let launched = launches[label.pid],
                let original = originals[tile.id]
            else { return nil }
            return Window(
                bundleID: label.bundleID, pid: label.pid, launched: launched, original: original,
                home: tile.home.rect, page: tile.page, parent: tile.parent, size: tile.size,
                weight: tile.weight,
                cut: [Int64(clamping: tile.cut.order), Int64(clamping: tile.cut.axis), tile.cut.ratio],
                floating: tile.floating, layer: tile.state.layer, pseudo: tile.state.pseudo)
        }
    }

    static func read(from url: URL) -> SessionMemory? {
        guard let data = try? Data(contentsOf: url), data.count <= 1_048_576,
            let memory = try? JSONDecoder().decode(SessionMemory.self, from: data), memory.version == 1,
            memory.windows.count <= 1024
        else { return nil }
        return memory
    }

    func write(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

/// A window from the previous session that has not been seen again yet.
/// Its tile stays reserved while the app may still open it.
struct ExpectedWindow: Sendable {
    let id: UInt64
    let window: SessionMemory.Window

    /// Only windows of the same process can be told apart by their frames.
    /// After a restart of the app the nearest one is the best guess.
    func distance(to app: ApplicationInfo, _ rect: CGRect, running: Set<pid_t>) -> CGFloat? {
        if window.pid == app.pid && window.launched == app.launched { return offset(rect) }
        guard window.bundleID == app.bundleID, !app.bundleID.isEmpty, !running.contains(window.pid) else {
            return nil
        }
        return 1_000_000 + offset(rect)
    }

    private func offset(_ rect: CGRect) -> CGFloat {
        [window.original, window.home].map {
            abs($0.minX - rect.minX) + abs($0.minY - rect.minY) + abs($0.width - rect.width)
                + abs($0.height - rect.height)
        }.min() ?? 0
    }

    /// A floating window returns to its place, unless it was moved while
    /// Rektile was not running.
    func home(for app: ApplicationInfo, at rect: CGRect) -> CGRect {
        window.pid == app.pid && window.launched == app.launched
            && window.original.approximatelyEquals(rect, tolerance: 2) ? window.home : rect
    }
}

extension Engine {
    /// Reserve the tiles of an earlier session as sleeping windows. They
    /// wake up in place when their windows are found.
    mutating func resume(_ memory: SessionMemory, trees: Bool) -> [ExpectedWindow] {
        let pages = memory.desks.map { desk in names.firstIndex(of: desk.name).map { UInt64($0 + 1) } }
        func page(_ old: UInt64) -> UInt64? {
            old > 0 && old <= UInt64(pages.count) ? pages[Int(old) - 1] : nil
        }
        var next = self
        if trees {
            for (saved, page) in zip(memory.desks, pages) {
                guard let page else { continue }
                next.desks[Int(page) - 1].layout = saved.layout
                next.desks[Int(page) - 1].ratio = saved.ratio
                next.desks[Int(page) - 1].automatic = saved.automatic
                next.desks[Int(page) - 1].scrolling = saved.scrolling
                next.desks[Int(page) - 1].columns = saved.columns
                next.desks[Int(page) - 1].start = saved.start
            }
        }
        let branches = memory.branches.compactMap { saved in
            page(saved.page).map {
                rektile_Branch(
                    id: saved.id, page: $0, parent: saved.parent, style: saved.style, size: saved.size)
            }
        }
        var expected: [ExpectedWindow] = []
        var tiles: [Tile] = []
        for saved in memory.windows {
            guard let page = page(saved.page), saved.cut.count == 3 else { continue }
            var tile = Tile()
            tile.id = UInt64(tiles.count + 1)
            tile.page = page
            tile.home = Frame(saved.home)
            tile.frame = tile.home
            tile.floating = saved.floating
            tile.sleeping = true
            tile.parent = branches.contains { $0.id == saved.parent } ? saved.parent : 0
            tile.size = saved.size
            tile.weight = saved.weight
            tile.cut = rektile_Cut(
                order: UInt64(clamping: saved.cut[0]), axis: UInt64(clamping: saved.cut[1]), ratio: saved.cut[2]
            )
            tile.state.layer = saved.layer
            tile.state.pseudo = saved.pseudo
            tiles.append(tile)
            expected.append(ExpectedWindow(id: tile.id, window: saved))
        }
        next.reserve(tiles, branches: branches, serial: memory.serial)
        if let current = page(memory.current) { next.session.current = current }
        for screen in memory.screens { next.remember(page(screen.page), on: screen.id) }
        // The engine checks every table before it uses one. Start afresh if
        // the file does not describe a state that it could have written.
        var trial = next
        let area = WorkArea(id: 1, area: Frame(CGRect(x: 0, y: 0, width: 1600, height: 1000)), page: 0)
        guard (try? trial.observe(tiles.map(Self.placeholder), areas: [area])) != nil else { return [] }
        self = next
        return expected
    }

    static func placeholder(_ tile: Tile) -> ObservedWindow {
        ObservedWindow(
            id: tile.id, frame: tile.home, route: tile.page, app: 0, floating: tile.floating, sleeping: true,
            min_width: 0, min_height: 0)
    }
}
