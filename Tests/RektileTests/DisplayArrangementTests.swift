import AppKit
import Testing

@testable import Rektile

private func screen(_ id: UInt64, _ uuid: String, x: CGFloat = 0, width: CGFloat = 1600) -> Display {
    let area = CGRect(x: x, y: 0, width: width, height: 1000)
    return Display(id: id, name: uuid, bounds: area, usable: area, uuid: uuid)
}

private func window(_ id: UInt64, x: Int = 100, floating: Bool = false) -> ObservedWindow {
    ObservedWindow(
        id: id, frame: Frame(CGRect(x: x, y: 100, width: 500, height: 400)), route: 0, app: 9,
        floating: floating, sleeping: false, min_width: 0, min_height: 0)
}

struct DisplayArrangementTests {
    private let laptop = screen(1, "laptop")
    private let desk = screen(2, "desk", x: 1600, width: 2400)

    private func observe(_ engine: Engine, _ seen: [ObservedWindow], _ displays: [Display]) throws -> Engine {
        var next = engine
        next.assign(displays, pins: [])
        try next.observe(next.placing(seen, from: engine), areas: displays.map(\.workArea))
        return next
    }

    private let start = ContinuousClock.now

    private func change(
        _ arrangements: inout DisplayArrangements, _ old: [Display], _ new: [Display], _ engine: Engine,
        _ seconds: Int
    ) throws -> Engine {
        let found = arrangements.change(from: old, to: new, leaving: engine, now: start + .seconds(seconds))
        return try #require(found)
    }

    private func changes(
        _ arrangements: inout DisplayArrangements, _ old: [Display], _ new: [Display], _ engine: Engine,
        _ seconds: Int
    ) -> Bool {
        arrangements.change(from: old, to: new, leaving: engine, now: start + .seconds(seconds)) != nil
    }

    private func shape(_ engine: Engine) -> [String] {
        engine.tiles.map { "\($0.id) on \($0.page) \($0.floating) \($0.frame.rect)" }
            + engine.screens.map { "display \($0.id) shows \($0.page)" }
            + engine.desks.map { "layout \($0.layout) \($0.ratio) \($0.focused)" }
    }

    @Test func everySetOfDisplaysHasItsOwnArrangement() throws {
        var arrangements = DisplayArrangements()
        let both = [laptop, desk]
        let seen = [window(1), window(2), window(3), window(4, x: 1900, floating: true)]
        var docked = try observe(Engine(), seen, both)
        for command in ["place 2 2", "layout grid", "ratio 30"] { try docked.execute(command) }
        #expect(!changes(&arrangements, both, both, docked, 60))

        #expect(!changes(&arrangements, both, [laptop], docked, 60))
        var alone = try observe(docked, seen, [laptop])
        for command in ["place 1 5", "place 3 5", "workspace 5", "layout rows"] { try alone.execute(command) }

        let back = try change(&arrangements, [laptop], both, alone, 120)
        let restored = try observe(back, seen, both)
        #expect(shape(restored) == shape(docked))

        let left = try change(&arrangements, both, [laptop], restored, 180)
        #expect(shape(try observe(left, seen, [laptop])) == shape(alone))
    }

    @Test func windowsThatClosedOrOpenedMeanwhileFitIn() throws {
        var arrangements = DisplayArrangements()
        let both = [laptop, desk]
        var docked = try observe(Engine(), [window(1), window(2), window(3)], both)
        try docked.execute("place 2 2")
        _ = changes(&arrangements, both, [laptop], docked, 60)
        var alone = try observe(docked, [window(1), window(3), window(8)], [laptop])
        try alone.execute("place 8 4")
        let back = try change(&arrangements, [laptop], both, alone, 120)
        var restored = back
        restored.assign(both, pins: [])
        let seen = restored.placing([window(1), window(3), window(8)], from: alone)
        try restored.observe(seen, areas: both.map(\.workArea))
        #expect(restored.tiles.map(\.id).sorted() == [1, 3, 8])
        #expect(restored.tiles.first { $0.id == 8 }?.page == 4)
        #expect(restored.tiles.first { $0.id == 1 }?.page == docked.tiles.first { $0.id == 1 }?.page)
    }

    @Test func aStageOfWakingUpIsNotRemembered() throws {
        var arrangements = DisplayArrangements()
        let both = [laptop, desk]
        let seen = [window(1), window(2)]
        var docked = try observe(Engine(), seen, both)
        try docked.execute("place 2 2")
        _ = changes(&arrangements, both, [laptop], docked, 60)
        let stage = try observe(docked, seen, [laptop])
        // The other display follows two seconds later, with a new number.
        let renumbered = [laptop, screen(7, "desk", x: 1600, width: 2400)]
        let back = try change(&arrangements, [laptop], renumbered, stage, 62)
        let restored = try observe(back, seen, renumbered)
        #expect(restored.tiles.map(\.frame.rect) == docked.tiles.map(\.frame.rect))
        #expect(
            restored.screens.map(\.id) == [1, 7] && restored.screens.map(\.page) == docked.screens.map(\.page))
        #expect(!changes(&arrangements, renumbered, [laptop], restored, 90))
        // The same display at another resolution is another set.
        let smaller = [laptop, screen(7, "desk", x: 1600, width: 1920)]
        #expect(!DisplayArrangements.same(both, smaller) && DisplayArrangements.same(both, renumbered))
    }
}

extension AccessibilityTests {
    /// The halves of the real display stand in for two of them.
    @Test @MainActor func reconnectingADisplayBringsTheArrangementBack() async throws {
        try #require(Accessibility.trusted)
        let fixture = Process()
        fixture.executableURL = URL(
            fileURLWithPath: try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"]))
        fixture.standardInput = Pipe()
        try fixture.run()
        defer { if fixture.isRunning { fixture.terminate() } }
        let pid = fixture.processIdentifier
        let application = AXUIElement.application(pid)
        for _ in 0..<100 where application.windows?.count != 4 { try await Task.sleep(for: .milliseconds(25)) }
        let physical = try #require(Display.connected().first)
        let area = physical.usable.insetBy(dx: 0, dy: 20)
        let halves = area.divided(atDistance: (area.width / 2).rounded(), from: .minXEdge)
        let left = Display(id: 501, name: "Left", bounds: halves.slice, usable: halves.slice)
        let right = Display(id: 502, name: "Right", bounds: halves.remainder, usable: halves.remainder)
        var connected = [left, right]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Controller(
            store: SettingsStore(directory: folder), support: folder,
            desktop: DesktopSource(
                displays: { connected },
                applications: {
                    [
                        ApplicationInfo(
                            pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
                    ]
                }, frontmost: { pid }, activate: { _ in }, isConnected: { _ in true }))
        let profile = "persistent-workspaces = ['1', '2', '3']\n[mode.main.binding]\nalt-1 = 'workspace 1'\n"
        try app.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(profile.utf8)), save: false)
        app.setRestoreDisplays(true)
        app.arrangements.settled = .zero
        app.start()
        for _ in 0..<120 where app.engine.tiles.filter({ !$0.sleeping }).count != 3 {
            try await Task.sleep(for: .milliseconds(20))
        }
        await app.writeTask?.value

        func change(to displays: [Display]) async {
            connected = displays
            app.scheduleScan(.screens, immediately: true)
            await app.refreshTask?.value
            await app.writeTask?.value
        }
        func arranged() -> Bool {
            let frames = (application.windows ?? []).compactMap { $0.snapshot()?.rect }
            let visible = app.engine.tiles.filter { app.engine.visiblePages.contains($0.page) }
            return visible.allSatisfy { tile in
                frames.contains { $0.approximatelyEquals(tile.frame.rect, tolerance: 2) }
            }
        }
        func plan() -> [UInt64: CGRect] {
            Dictionary(uniqueKeysWithValues: app.engine.tiles.map { ($0.id, $0.frame.rect) })
        }
        let ids = app.engine.tiles.map(\.id)
        try #require(ids.count == 3)
        for command in [
            "move-node-to-workspace --window-id \(ids[0]) 1", "move-node-to-workspace --window-id \(ids[1]) 2",
            "move-node-to-workspace --window-id \(ids[2]) 2", "workspace 2", "layout v_tiles",
        ] {
            _ = try? app.dispatch(command, activate: false)
        }
        await app.writeTask?.value
        let docked = plan()
        #expect(app.engine.screens.count == 2 && app.engine.visiblePages == [1, 2] && arranged())

        await change(to: [left])
        #expect(app.engine.screens.count == 1 && arranged() && plan() != docked)
        try app.dispatch("move-node-to-workspace --window-id \(ids[1]) 1", activate: false)
        try app.dispatch("workspace 1", activate: false)
        await app.writeTask?.value
        let alone = (app.engine.page, plan())

        await change(to: [left, right])
        #expect(plan() == docked && app.engine.visiblePages == [1, 2] && arranged())
        // Undo leaves the windows where they were before.
        try app.dispatch("undo", activate: false)
        await app.writeTask?.value
        #expect(app.engine.tiles.first { $0.id == ids[1] }?.page == 1 && arranged())
        try app.dispatch("redo", activate: false)
        await app.writeTask?.value
        #expect(plan() == docked && arranged())

        await change(to: [left])
        #expect(app.engine.page == alone.0 && plan()[ids[0]] == alone.1[ids[0]] && arranged())
        await app.shutDown()
        app.events.stop()
        app.hotkeys.stop()
    }
}
