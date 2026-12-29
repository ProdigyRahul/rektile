import AppKit
import Testing

@testable import Rektile

@Test @MainActor func onlyAHeldBorderResizesATile() {
    let tile = CGRect(x: 100, y: 50, width: 600, height: 400)
    func moved(_ frame: CGRect, _ start: CGPoint, _ end: CGPoint) -> [Int]? {
        Controller.draggedBorders(from: tile, to: frame, along: (start, end))
    }
    let wider = CGRect(x: 100, y: 50, width: 680, height: 400)
    #expect(moved(wider, .init(x: 703, y: 200), .init(x: 900, y: 200)) == [0, 0, 80, 0])
    #expect(moved(wider, .init(x: 740, y: 200), .init(x: 781, y: 200)) == [0, 0, 80, 0])
    // The app grew after a click somewhere inside it.
    #expect(moved(wider, .init(x: 400, y: 200), .init(x: 400, y: 200)) == nil)
    let corner = CGRect(x: 60, y: 90, width: 640, height: 360)
    #expect(moved(corner, .init(x: 99, y: 51), .init(x: 60, y: 91)) == [-40, 40, 0, 0])
    #expect(moved(tile.offsetBy(dx: 40, dy: 0), .init(x: 99, y: 60), .init(x: 139, y: 60)) == nil)
    #expect(moved(tile, .init(x: 100, y: 50), .init(x: 100, y: 50)) == nil)
}

@Test func nestedLayoutsAndNewWorkspacesComeBack() throws {
    let text = "persistent-workspaces = ['1', '2']\n[mode.main.binding]\nalt-1 = 'workspace 1'\n"
    let profile = try AeroProfile.parse(Data(text.utf8))
    var engine = Engine()
    engine.configure(profile)
    let area = WorkArea(id: 1, area: Frame(CGRect(x: 0, y: 0, width: 1600, height: 1000)), page: 0)
    let frame = CGRect(x: 100, y: 100, width: 500, height: 400)
    let seen = (1...4).map {
        ObservedWindow(
            id: $0, frame: Frame(frame), route: 0, app: 9, floating: false, sleeping: false, min_width: 0,
            min_height: 0)
    }
    for count in 1...4 { try engine.observe(Array(seen.prefix(count)), areas: [area], active: UInt64(count)) }
    try engine.execute("join-with left")
    try engine.execute("move-node-to-workspace --window-id 1 web")
    let memory = SessionMemory(
        engine: engine, keymap: .aerospace,
        labels: Dictionary(
            uniqueKeysWithValues: (1...4).map {
                ($0, WindowLabel(id: $0, name: "App", bundleID: "app", pid: 9))
            }),
        originals: Dictionary(uniqueKeysWithValues: (1...4).map { ($0, frame) }), launches: [9: 5])
    #expect(!memory.branches.isEmpty)
    var fresh = Engine()
    fresh.configure(profile)
    let expected = fresh.resume(memory, trees: true)
    #expect(expected.count == 4)
    let woken = fresh.tiles.map {
        ObservedWindow(
            id: $0.id, frame: Frame(frame), route: 0, app: 9, floating: false, sleeping: false, min_width: 0,
            min_height: 0)
    }
    try fresh.observe(woken, areas: [area])
    func shape(_ engine: Engine) -> [String] {
        engine.tiles.map {
            "\(engine.key($0.page)) \(engine.visiblePages.contains($0.page) ? $0.frame.rect : .zero)"
        }
    }
    #expect(shape(fresh) == shape(engine) && shape(fresh).contains { $0.hasPrefix("web") })
}

@Test func windowsFindTheirOwnPlaces() throws {
    func window(_ original: CGRect, frame: CGRect, floating: Bool = false) -> SessionMemory.Window {
        SessionMemory.Window(
            bundleID: "app", pid: 612, launched: 5, original: original, home: original, frame: frame, page: 1,
            parent: 0, size: 0, weight: 100, cut: [0, 0, 50], floating: floating, layer: 0, pseudo: false)
    }
    let left = CGRect(x: 100, y: 100, width: 700, height: 600)
    let right = CGRect(x: 850, y: 100, width: 700, height: 600)
    let same = ApplicationInfo(pid: 612, name: "App", bundleID: "app", launched: 5, hidden: false)
    let reopened = ApplicationInfo(pid: 700, name: "App", bundleID: "app", launched: 900, hidden: false)
    let stranger = ApplicationInfo(pid: 612, name: "Other", bundleID: "other", launched: 900, hidden: false)
    // Rektile crashed, so both windows are still where it had put them.
    let swapped = [
        ExpectedWindow(id: 1, window: window(left, frame: right)),
        ExpectedWindow(id: 2, window: window(right.offsetBy(dx: 0, dy: 90), frame: left)),
    ]
    let frames = [left.offsetBy(dx: 40, dy: 0), right]
    #expect(
        swapped.match(same, right, floats: false, others: frames, running: [same.process], known: false) == 0)
    // The other window has a better claim to the first place.
    #expect(
        swapped.match(same, frames[0], floats: false, others: frames, running: [same.process], known: false)
            == 1)
    // A window that opens later is new.
    #expect(
        swapped.match(same, frames[0], floats: false, others: frames, running: [same.process], known: true)
            == nil)
    // Another app got the old process identifier after a restart.
    let running: Set = [stranger.process, reopened.process]
    #expect(swapped.match(reopened, right, floats: false, others: [], running: running, known: false) == 0)
    #expect(swapped.match(stranger, right, floats: false, others: [], running: running, known: false) == nil)
    // A splash screen does not take the place of the main window.
    #expect(swapped.match(reopened, right, floats: true, others: [], running: running, known: false) == nil)
}

@Test func aHiddenFloatingWindowReturnsToItsDisplay() throws {
    let one = WorkArea(id: 1, area: Frame(CGRect(x: 0, y: 0, width: 1600, height: 1000)), page: 0)
    let two = WorkArea(id: 2, area: Frame(CGRect(x: 1600, y: 0, width: 1600, height: 1000)), page: 0)
    let home = CGRect(x: 2000, y: 200, width: 500, height: 400)
    func seen(_ frame: CGRect) -> [ObservedWindow] {
        [
            ObservedWindow(
                id: 3, frame: Frame(frame), route: 0, app: 9, floating: true, sleeping: false, min_width: 0,
                min_height: 0)
        ]
    }
    var engine = Engine()
    try engine.observe([], areas: [one, two])
    try engine.observe(engine.keepingHiddenFloats(seen(home)), areas: [one, two])
    let page = engine.tiles[0].page
    // macOS moves the window to the display that is left, and back again.
    let moved = home.offsetBy(dx: -1200, dy: 0)
    try engine.observe(engine.keepingHiddenFloats(seen(moved)), areas: [one])
    try engine.observe(engine.keepingHiddenFloats(seen(moved)), areas: [one, two])
    #expect(engine.tiles[0].page == page && engine.tiles[0].frame.rect == home)
}

@Test func aDamagedSessionIsIgnored() throws {
    var engine = Engine()
    let area = WorkArea(id: 1, area: Frame(CGRect(x: 0, y: 0, width: 1200, height: 800)), page: 0)
    let seen = (1...3).map {
        ObservedWindow(
            id: $0, frame: Frame(CGRect(x: 40, y: 40, width: 500, height: 400)), route: $0 == 3 ? 2 : 1, app: 9,
            floating: $0 == 2, sleeping: false, min_width: 0, min_height: 0)
    }
    try engine.observe(seen, areas: [area])
    let label = { WindowLabel(id: $0, name: "App", bundleID: "app", pid: 9) }
    let frames = Dictionary(uniqueKeysWithValues: seen.map { ($0.id, $0.frame.rect) })
    let memory = SessionMemory(
        engine: engine, keymap: .rektile,
        labels: Dictionary(uniqueKeysWithValues: seen.map { ($0.id, label($0.id)) }),
        originals: frames, launches: [9: 5])
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("session.json")
    try memory.write(to: url)
    #expect(SessionMemory.read(from: url) == memory)
    var fresh = Engine()
    let expected = fresh.resume(memory, trees: false)
    #expect(expected.map(\.window.page) == [1, 1, 2] && fresh.tiles.map(\.floating) == [false, true, false])
    // The same process is recognized by frame, another one only once it quit.
    let same = ApplicationInfo(pid: 9, name: "App", bundleID: "app", launched: 5, hidden: false)
    let newer = ApplicationInfo(pid: 12, name: "App", bundleID: "app", launched: 80, hidden: false)
    let rect = CGRect(x: 40, y: 40, width: 500, height: 400)
    #expect(expected[0].distance(to: same, rect, running: [same.process]) == 0)
    #expect(expected[0].distance(to: newer, rect, running: [same.process, newer.process]) == nil)
    #expect(expected[0].distance(to: newer, rect, running: [newer.process]) != nil)
    var damaged = memory
    damaged.windows[0].weight = -4
    var untouched = Engine()
    #expect(untouched.resume(damaged, trees: false).isEmpty && untouched.tiles.isEmpty)
    func rejects(_ change: (inout SessionMemory) -> Void) throws -> Bool {
        var broken = memory
        change(&broken)
        try broken.write(to: url)
        return SessionMemory.read(from: url) == nil
    }
    #expect(try rejects { $0.windows[0].home.origin.x = 1e300 })
    #expect(try rejects { $0.windows[0].frame.size.width = -5 })
    #expect(try rejects { $0.serial = UInt64.max - 4100 })
    #expect(
        try rejects {
            $0.serial = 5000
            $0.branches = (1...1100).map { .init(id: $0, page: 1, parent: 0, style: 2, size: 0) }
        })
    try Data("{\"version\":1".utf8).write(to: url)
    #expect(SessionMemory.read(from: url) == nil)
}

@Test func hiddenWindowsStayClearOfADockOnTheRight() {
    let left = Display(
        id: 1, name: "Left", bounds: CGRect(x: -1200, y: 0, width: 1200, height: 800),
        usable: CGRect(x: -1200, y: 25, width: 1200, height: 775))
    func main(dock: CGFloat) -> Display {
        Display(
            id: 2, name: "Main", bounds: CGRect(x: 0, y: 0, width: 1800, height: 1100),
            usable: CGRect(x: 0, y: 30, width: 1800 - dock, height: 1070), dockAtRight: dock > 0)
    }
    let size = CGSize(width: 700, height: 500)
    #expect([left, main(dock: 0)].parking(size) == CGPoint(x: 1799, y: 1068))
    #expect([left, main(dock: 90)].parking(size) == CGPoint(x: -1899, y: 768))
}

@Test func aRestoredWindowIsAlwaysWithinReach() {
    let screen = Display(
        id: 1, name: "Main", bounds: CGRect(x: 0, y: 0, width: 1800, height: 1100),
        usable: CGRect(x: 0, y: 30, width: 1800, height: 1000))
    let good = CGRect(x: 200, y: 90, width: 600, height: 400)
    let gone = CGRect(x: 2600, y: 90, width: 600, height: 400)
    let corner = CGRect(x: 1799, y: 998, width: 600, height: 400)
    #expect([screen].reachable(good, or: gone) == good)
    #expect([screen].reachable(corner, or: good) == good)
    #expect([screen].reachable(gone, or: corner) == CGRect(x: 600, y: 330, width: 600, height: 400))
    #expect([Display]().reachable(gone, or: good) == gone)
}

@Test func aDisplayGetsItsWorkspaceBack() throws {
    let area = { (id: UInt64) in
        WorkArea(id: id, area: Frame(CGRect(x: Double(id) * 1000, y: 0, width: 1000, height: 800)), page: 0)
    }
    var engine = Engine()
    try engine.observe([], areas: [area(1), area(2)])
    try engine.execute("focus-monitor right")
    try engine.execute("workspace 5")
    try engine.execute("focus-monitor left")
    #expect(engine.screens.map(\.page) == [1, 5])
    try engine.observe([], areas: [area(1)])
    try engine.observe([], areas: [area(1), area(2)])
    #expect(engine.screens.map(\.page) == [1, 5])
    // Another display may show it by now.
    try engine.observe([], areas: [area(1)])
    try engine.execute("workspace 5")
    try engine.observe([], areas: [area(1), area(2)])
    #expect(engine.screens[0].page == 5 && engine.screens[1].page != 5)
}

/// Windows can leave an app's list without closing.
extension AccessibilityTests {
    @MainActor private func order(_ app: Controller) -> [UInt64] { app.engine.visibleTiles.map(\.id) }

    @Test @MainActor func aTabKeepsTheTileOfItsWindow() async throws {
        let session = try await Session()
        let app = session.app
        let before = order(app)
        for key in ["t", "s", "s"] as [Character] {
            try session.send(key)
            try await Task.sleep(for: .milliseconds(500))
            await app.writeTask?.value
            #expect(order(app) == before, "\(key)")
            #expect(app.engine.tiles.count == 3, "\(key)")
        }
        // The hidden tab still moves with its window.
        try app.dispatch("layout v_tiles", activate: false)
        await app.writeTask?.value
        try session.send("s")
        try await Task.sleep(for: .milliseconds(500))
        await app.writeTask?.value
        #expect(order(app) == before)
        await session.end()
    }

    @Test @MainActor func fullscreenKeepsEveryOtherWindowInPlace() async throws {
        let session = try await Session()
        let app = session.app
        try app.dispatch("move-node-to-workspace 2", activate: false)
        await app.writeTask?.value
        let before = Dictionary(uniqueKeysWithValues: app.engine.tiles.map { ($0.id, $0.page) })
        #expect(Set(before.values) == [1, 2])
        try session.send("f")
        #expect(try await session.eventually { !app.fullscreen.isEmpty })
        try await Task.sleep(for: .seconds(1))
        #expect(Dictionary(uniqueKeysWithValues: app.engine.tiles.map { ($0.id, $0.page) }) == before)
        try session.send("f")
        #expect(try await session.eventually { app.fullscreen.isEmpty })
        #expect(try await session.eventually { session.arranged() })
        #expect(Dictionary(uniqueKeysWithValues: app.engine.tiles.map { ($0.id, $0.page) }) == before)
        await session.end()
    }

    @Test @MainActor func nothingClosesBehindTheLockScreen() async throws {
        let session = try await Session()
        let info = ApplicationInfo(
            pid: session.fixture.processIdentifier, name: "Fixture", bundleID: "fixture", launched: 1,
            hidden: false)
        let folder = session.folder.appendingPathComponent("locked")
        let journal = RecoveryJournal(url: folder.appendingPathComponent("recovery.json"))
        let locked = WindowServer(journal: journal, sessionIsVisible: { false })
        #expect(await locked.scan(apps: [info], frontmost: nil, rules: []).seen.count == 3)
        try session.send("c")
        try await Task.sleep(for: .milliseconds(300))
        #expect(await locked.scan(apps: [info], frontmost: nil, rules: []).unavailable)
        #expect(session.app.engine.tiles.count == 2)
        await session.end()
    }

    @Test @MainActor func onlyAChosenAppRevealsItsWorkspace() async throws {
        var quit = false
        let session = try await Session(departed: { _ in quit })
        let app = session.app
        let pid = session.fixture.processIdentifier
        try app.dispatch("workspace 2", activate: true)
        await app.writeTask?.value
        for (departed, page) in [(true, UInt64(2)), (false, 1)] {
            quit = departed
            app.scheduleScan(.activation(pid + 1), immediately: true)
            app.scheduleScan(.activation(pid), immediately: true)
            await app.refreshTask?.value
            await app.writeTask?.value
            #expect(app.engine.page == page)
        }
        await session.end()
    }

    @Test @MainActor func aDialogStaysOnItsWorkspace() async throws {
        let session = try await Session()
        let app = session.app
        let tiles = app.engine.visibleTiles.map(\.frame.rect)
        try session.send("d")
        #expect(try await session.eventually { app.engine.tiles.count == 4 })
        await app.writeTask?.value
        let dialog = try #require(app.engine.tiles.first { $0.floating })
        #expect(app.engine.visibleTiles.filter { !$0.floating }.map(\.frame.rect) == tiles)
        #expect(session.shown().contains { $0.approximatelyEquals(dialog.frame.rect) })
        try app.dispatch("workspace 2", activate: false)
        await app.writeTask?.value
        #expect(session.shown().isEmpty)
        try app.dispatch("workspace 1", activate: false)
        await app.writeTask?.value
        #expect(session.shown().count == 4)
        #expect(session.shown().contains { $0.approximatelyEquals(dialog.frame.rect) })
        #expect(app.message == nil)
        try session.send("D")
        #expect(try await session.eventually { app.engine.tiles.count == 3 })
        await session.end()
    }

    @Test @MainActor func loggingOutKeepsTheWholeLayout() async throws {
        let session = try await Session()
        let app = session.app
        app.prepareForLogout()
        #expect(try await session.eventually { SessionMemory.read(from: app.memoryURL)?.windows.count == 3 })
        // A callback is not a sign that the user is still there.
        app.callback(["layout columns"])
        #expect(app.logoutUntil != nil)
        // macOS now quits the apps one after another, and Rektile last.
        try session.send("c")
        #expect(try await session.eventually { app.engine.tiles.count == 2 })
        await app.shutDown()
        #expect(SessionMemory.read(from: app.memoryURL)?.windows.count == 3)
        await session.end()
    }

    @Test @MainActor func aRestartWaitsForHiddenWindows() async throws {
        let session = try await Session()
        let app = session.app
        try app.dispatch("move-node-to-workspace 2", activate: false)
        await app.writeTask?.value
        let pages = app.engine.tiles.map(\.page)
        await app.shutDown()
        session.visibility.hidden = true
        let again = try await session.launch(expecting: 0)
        #expect(again.engine.tiles.map(\.page) == pages && again.engine.tiles.allSatisfy(\.sleeping))
        // Saving meanwhile must not forget them.
        await again.remember()
        #expect(SessionMemory.read(from: again.memoryURL)?.windows.count == 3)
        session.visibility.hidden = false
        again.scheduleScan(.applications)
        #expect(try await session.eventually { again.engine.tiles.allSatisfy { !$0.sleeping } })
        #expect(again.engine.tiles.map(\.page) == pages)
        await again.shutDown()
        await session.end()
    }

    @Test @MainActor func aRestartPutsWindowsBack() async throws {
        let session = try await Session()
        let app = session.app
        try app.dispatch("move-node-to-workspace 2", activate: false)
        try app.dispatch("layout v_tiles", activate: false)
        try app.dispatch("resize smart +60", activate: false)
        await app.writeTask?.value
        #expect(try await session.eventually { app.confirmedFocus == app.engine.selected })
        func shape(_ app: Controller) -> [String] {
            app.engine.tiles.map {
                "\($0.page) \($0.floating) \($0.page == app.engine.page ? $0.frame.rect : .zero)"
            }
        }
        let before = shape(app)
        let again = try await session.relaunch()
        #expect(shape(again) == before)
        #expect(session.originals.count == 3 && again.engine.tiles.allSatisfy { !$0.sleeping })
        let text = try String(contentsOf: again.memoryURL, encoding: .utf8)
        #expect(!text.contains("title"))
        await again.shutDown()
        for (window, frame) in zip(session.windows, session.originals) {
            #expect(window.snapshot()?.rect.approximatelyEquals(frame) == true)
        }
        await session.end()
    }

    @Test @MainActor func windowsReturnFromTheLeftEdge() async throws {
        let session = try await Session(dockAtRight: true)
        let app = session.app
        for _ in 0..<2 {
            try app.dispatch("workspace 2", activate: false)
            await app.writeTask?.value
            #expect(
                session.windows.allSatisfy { $0.snapshot().map { $0.rect.maxX <= 1 && !$0.minimized } == true })
            try app.dispatch("workspace 1", activate: false)
            await app.writeTask?.value
            #expect(session.arranged())
        }
        try app.dispatch("workspace 2", activate: false)
        await app.writeTask?.value
        await app.shutDown()
        for (window, frame) in zip(session.windows, session.originals) {
            #expect(window.snapshot()?.rect.approximatelyEquals(frame) == true)
        }
        await session.end()
    }

    @Test @MainActor func choosingAnotherWindowOfTheAppRevealsIt() async throws {
        let session = try await Session()
        let app = session.app
        let moved = app.engine.selected
        try app.dispatch("move-node-to-workspace 2", activate: true)
        await app.writeTask?.value
        #expect(try await session.eventually { app.confirmedFocus == app.engine.selected })
        #expect(app.engine.page == 1 && app.engine.selected != moved)
        let parked = try #require(
            session.windows.first { $0.snapshot().map { $0.rect.minX > session.bounds.maxX - 8 } == true })
        #expect(parked.raise())
        // macOS reports the main and the focused window. The second event can
        // arrive while the first one is being looked into.
        for _ in 0..<2000 where app.reading == nil { try await Task.sleep(for: .microseconds(100)) }
        app.scheduleScan(.focus)
        #expect(try await session.eventually { app.engine.page == 2 && app.engine.selected == moved })
        await app.writeTask?.value
        #expect(session.arranged())
        await session.end()
    }

    @Test @MainActor func aSheetCountsAsItsWindow() async throws {
        let session = try await Session()
        try session.send("h")
        let application = AXUIElement.application(session.fixture.processIdentifier)
        #expect(try await session.eventually { application.focusedWindow?.parentWindow != nil })
        let focused = await session.app.server.visibleFocus(in: session.fixture.processIdentifier)
        #expect(focused != nil && focused == session.app.engine.selected)
        await session.end()
    }

    @Test @MainActor func closingAWindowKeepsTheKeyboardOnItsWorkspace() async throws {
        let session = try await Session()
        let app = session.app
        let frame = try #require(session.windows.first).snapshot()?.rect
        let subject = try #require(app.engine.tiles.first { $0.frame.rect.approximatelyEquals(frame ?? .null) })
        // Leave a window of the same app next in line on the hidden page.
        let other = try #require(app.engine.tiles.first { $0.id != subject.id })
        try app.dispatch("raise \(other.id)", activate: true)
        await app.writeTask?.value
        try app.dispatch("move-node-to-workspace 2", activate: true)
        await app.writeTask?.value
        try app.dispatch("raise \(subject.id)", activate: true)
        await app.writeTask?.value
        try session.send("c")
        #expect(try await session.eventually { app.engine.tiles.count == 2 })
        try await Task.sleep(for: .milliseconds(500))
        await app.writeTask?.value
        #expect(app.engine.page == 1)
        #expect(await app.server.isFocused(app.engine.selected))
        await session.end()
    }

    @Test @MainActor func draggingABorderResizesTheTile() async throws {
        let session = try await Session()
        let app = session.app
        try app.dispatch("layout h_tiles", activate: false)
        await app.writeTask?.value
        await app.refreshTask?.value
        let first = try #require(app.engine.visibleTiles.first { $0.id == app.engine.selected })
        let element = try #require(
            session.windows.first { $0.snapshot()?.rect.approximatelyEquals(first.frame.rect) == true })
        let last = app.engine.visibleTiles.max { $0.frame.x < $1.frame.x }?.id == first.id
        var dragged = first.frame.rect
        if last { dragged.origin.x -= 60 }
        dragged.size.width += 60
        let border = last ? first.frame.rect.minX : first.frame.rect.maxX
        #expect(element.place(dragged, from: first.frame.rect))
        app.isDragging = true
        app.dragPath = (CGPoint(x: border, y: dragged.midY), CGPoint(x: border, y: dragged.midY))
        app.scheduleScan(.frame, immediately: true)
        // Its own frame events can replace this scan with a later one.
        #expect(try await session.eventually { !app.isDragging })
        await app.writeTask?.value
        #expect(app.engine.selectedTile?.frame.rect == dragged)
        #expect(session.arranged())
        try app.dispatch("undo", activate: false)
        await app.writeTask?.value
        #expect(app.engine.selectedTile?.frame.rect == first.frame.rect)
        await session.end()
    }

    @Test @MainActor func draggingALineResizesTheSnappedWindowsBesideIt() async throws {
        let session = try await Session()
        let app = session.app
        try app.selectProfile(.rectangle)
        try app.changeSnapping {
            var snap = $0.snapping
            snap.linked = true
            $0.snap = snap
        }
        let ids = app.engine.visibleTiles.map(\.id)
        try #require(ids.count == 3)
        for (id, place) in zip(ids, ["top-right", "bottom-right", "left-half"]) {
            try app.dispatch("raise \(id)", activate: true)
            try app.dispatch("snap \(place)", activate: true)
            await app.writeTask?.value
        }
        await app.refreshTask?.value
        let half = try #require(app.engine.selectedTile).frame.rect
        let element = try #require(
            session.windows.first { $0.snapshot()?.rect.approximatelyEquals(half) == true })
        var dragged = half
        dragged.size.width += 60
        #expect(element.place(dragged, from: half))
        app.isDragging = true
        app.dragPath = (CGPoint(x: half.maxX, y: half.midY), CGPoint(x: dragged.maxX, y: half.midY))
        app.scheduleScan(.frame, immediately: true)
        #expect(try await session.eventually { !app.isDragging })
        await app.writeTask?.value
        #expect(app.engine.selectedTile?.frame.rect == dragged)
        for id in ids.prefix(2) {
            let frame = try #require(app.engine.tiles.first { $0.id == id }).frame.rect
            #expect(abs(frame.minX - dragged.maxX) <= 2)
            #expect(session.shown().contains { $0.approximatelyEquals(frame, tolerance: 2) })
        }
        try app.dispatch("undo", activate: false)
        await app.writeTask?.value
        #expect(app.engine.selectedTile?.frame.rect == half)
        await session.end()
    }

    @Test @MainActor func tabsShowOneWindowOfAGroupAtATime() async throws {
        let session = try await Session()
        let app = session.app
        let tabs = WindowTabs()
        app.onChange = { tabs.update(app) }
        let ids = app.engine.visibleTiles.map(\.id)
        try #require(ids.count == 3)
        try app.dispatch("group with \(ids[1]) --window-id \(ids[0])", activate: true)
        await app.writeTask?.value
        #expect(try await session.eventually { session.shown().count == 2 })
        let group = try #require(app.engine.tabGroups(on: app.engine.page).first)
        let panel = try #require(tabs.panels[group.id])
        let top = try #require(NSScreen.screens.first).frame.maxY
        #expect(panel.isVisible && panel.frame == Display.accessibilityRect(group.bar, primaryTop: top))
        #expect(session.arranged())
        for id in [ids[1], ids[0], ids[1]] {
            #expect(app.perform("raise \(id)", activate: true))
            await app.writeTask?.value
            #expect(app.engine.selected == id && tabs.panels[group.id] === panel)
            #expect(try await session.eventually { session.shown().count == 2 && session.arranged() })
        }
        try app.dispatch("workspace 5", activate: true)
        await app.writeTask?.value
        #expect(tabs.panels.isEmpty && !panel.isVisible)
        try app.dispatch("workspace back", activate: true)
        await app.writeTask?.value
        #expect(tabs.panels.count == 1)
        try app.dispatch("group leave", activate: true)
        await app.writeTask?.value
        #expect(tabs.panels.isEmpty)
        #expect(try await session.eventually { session.shown().count == 3 && session.arranged() })
        await session.end()
    }

    @Test @MainActor func aBorrowedWindowComesAndGoes() async throws {
        let session = try await Session()
        let app = session.app
        let ids = app.engine.visibleTiles.map(\.id)
        let frames = app.engine.visibleTiles.map(\.frame.rect)
        try app.dispatch("workspace 5", activate: true)
        await app.writeTask?.value
        let here = app.engine.page
        try app.dispatch("borrow \(ids[1])", activate: true)
        await app.writeTask?.value
        #expect(try await session.eventually { session.shown().count == 1 && session.arranged() })
        #expect(try await session.eventually { app.confirmedFocus == ids[1] })
        // A scan must not move it anywhere else.
        app.scheduleScan(.frame, immediately: true)
        try await Task.sleep(for: .milliseconds(400))
        #expect(app.engine.page == here && app.engine.selectedTile?.loan.page == 1)
        try app.dispatch("borrow", activate: true)
        await app.writeTask?.value
        #expect(try await session.eventually { session.shown().isEmpty })
        #expect(app.engine.page == here)
        try app.dispatch("workspace 1", activate: true)
        await app.writeTask?.value
        #expect(try await session.eventually { session.shown().count == 3 && session.arranged() })
        #expect(app.engine.visibleTiles.map(\.id) == ids && app.engine.visibleTiles.map(\.frame.rect) == frames)
        await session.end()
    }
}
