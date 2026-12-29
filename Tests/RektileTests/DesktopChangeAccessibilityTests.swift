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
}
