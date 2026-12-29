import AppKit
import Testing

@testable import Rektile

extension AccessibilityTests {
    /// Two apps with three windows each, tiled side by side.
    @Test @MainActor func aFrozenAppDoesNotDelayTheWindowsOfAnother() async throws {
        try #require(Accessibility.trusted)
        let path = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        let fixtures = (0..<2).map { _ in Process() }
        let inputs = fixtures.map { _ in Pipe() }
        for (fixture, input) in zip(fixtures, inputs) {
            fixture.executableURL = URL(fileURLWithPath: path)
            fixture.standardInput = input
            try fixture.run()
        }
        defer { for fixture in fixtures where fixture.isRunning { fixture.terminate() } }
        let pids = fixtures.map(\.processIdentifier)
        for pid in pids {
            for _ in 0..<80 where AXUIElement.application(pid).windows?.count != 4 {
                try await Task.sleep(for: .milliseconds(25))
            }
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let display = try #require(Display.connected().first)
        let app = try Controller(
            store: SettingsStore(directory: folder), support: folder,
            desktop: DesktopSource(
                displays: { [display] },
                applications: {
                    pids.map {
                        ApplicationInfo(
                            pid: $0, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
                    }
                }, frontmost: { pids[1] }, activate: { _ in }))
        let profile = "persistent-workspaces = ['1']\n[mode.main.binding]\nalt-1 = 'workspace 1'\n"
        try app.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(profile.utf8)), save: false)
        app.start()
        for _ in 0..<120 where app.engine.tiles.filter({ !$0.sleeping }).count != 6 {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(400))
        await app.writeTask?.value

        let element = AXUIElement.application(pids[1])
        func arranged() -> Bool {
            let frames = (element.windows ?? []).compactMap { $0.snapshot()?.rect }
            return app.engine.visibleTiles.filter { app.labels[$0.id]?.pid == pids[1] }.allSatisfy { tile in
                frames.contains { $0.approximatelyEquals(tile.frame.rect, tolerance: 2) }
            }
        }
        #expect(app.engine.visibleTiles.count == 6 && arranged())
        // The first app stops answering for 0.9 seconds. Each request to it
        // takes 120 ms to time out, and it has three windows.
        try inputs[0].fileHandleForWriting.write(contentsOf: Data("9".utf8))
        try await Task.sleep(for: .milliseconds(15))
        let clock = ContinuousClock()
        let start = clock.now
        try app.dispatch("layout v_tiles", activate: false)
        while !arranged() && clock.now - start < .seconds(2) { try await Task.sleep(for: .milliseconds(4)) }
        let elapsed = clock.now - start
        #expect(elapsed < .milliseconds(240), "\(elapsed)")
        // The frozen app catches up once it answers again.
        await app.writeTask?.value
        try await Task.sleep(for: .milliseconds(1600))
        #expect(app.engine.visibleTiles.count == 6 && arranged())
        await app.shutDown()
        app.events.stop()
        app.hotkeys.stop()
    }

    /// One app is in front with three tiles. A window of the other one
    /// floats over two of them.
    @Test @MainActor func floatingWindowsReturnAboveTheTileYouLeave() async throws {
        try #require(Accessibility.trusted)
        let path = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        let fixtures = (0..<2).map { _ in Process() }
        defer { for fixture in fixtures where fixture.isRunning { fixture.terminate() } }
        for fixture in fixtures {
            fixture.executableURL = URL(fileURLWithPath: path)
            fixture.standardInput = Pipe()
            try fixture.run()
            for _ in 0..<80 where AXUIElement.application(fixture.processIdentifier).windows?.count != 4 {
                try await Task.sleep(for: .milliseconds(25))
            }
        }
        let pids = fixtures.map(\.processIdentifier)
        func eventually(_ condition: () -> Bool) async throws -> Bool {
            for _ in 0..<100 {
                if condition() { return true }
                try await Task.sleep(for: .milliseconds(20))
            }
            return condition()
        }
        // NSWorkspace only follows the front app in a process with a run loop.
        func front() -> pid_t? {
            pids.first { AXUIElement.application($0).flag(kAXFrontmostAttribute) }
        }
        _ = AXUIElement.application(pids[1]).setFlag(kAXFrontmostAttribute, true)
        try #require(try await eventually { front() == pids[1] })
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let display = try #require(Display.connected().first)
        let app = try Controller(
            store: SettingsStore(directory: folder), support: folder,
            desktop: DesktopSource(
                displays: { [display] },
                applications: {
                    pids.map {
                        ApplicationInfo(
                            pid: $0, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
                    }
                }, frontmost: front, activate: { _ in }))
        app.start()
        #expect(try await eventually { app.engine.tiles.filter { !$0.sleeping }.count == 6 })
        try app.dispatch("layout columns", activate: false)
        let float = try #require(app.engine.visibleTiles.first { app.labels[$0.id]?.pid == pids[0] }?.id)
        try app.dispatch("raise \(float)", activate: false)
        try app.dispatch("float", activate: false)
        await app.writeTask?.value
        let tiles = app.engine.visibleTiles.filter { app.labels[$0.id]?.pid == pids[1] }
        try #require(tiles.count == 3)
        let over = tiles[0].frame.rect.union(tiles[1].frame.rect).insetBy(dx: 60, dy: 160)
        let before = try #require(app.engine.tiles.first { $0.id == float }).frame.rect
        let element = try #require(
            AXUIElement.application(pids[0]).windows?.first {
                $0.snapshot()?.rect.approximatelyEquals(before, tolerance: 2) == true
            })
        element.place(over, from: before)
        #expect(
            try await eventually {
                app.engine.tiles.first { $0.id == float }.map { abs($0.frame.rect.minX - over.minX) < 3 }
                    == true
            })

        func depth(_ id: UInt64) -> Int? {
            guard let tile = app.engine.tiles.first(where: { $0.id == id }) else { return nil }
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
            return list?.firstIndex { window in
                guard window[kCGWindowOwnerPID as String] as? pid_t == app.labels[id]?.pid,
                    let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                    let rect = CGRect(dictionaryRepresentation: bounds)
                else { return false }
                return rect.approximatelyEquals(tile.frame.rect, tolerance: 3)
            }
        }
        func above(_ first: UInt64, _ second: UInt64) -> Bool {
            guard let first = depth(first), let second = depth(second) else { return false }
            return first < second
        }
        let (one, two) = (tiles[0].id, tiles[1].id)
        for id in [one, two] {
            try app.dispatch("raise \(id)", activate: true)
            #expect(try await eventually { app.confirmedFocus == id })
        }
        try await Task.sleep(for: .milliseconds(150))
        #expect(above(one, float) && above(two, float))
        try app.setLiftsFloats(true)
        for turn in 0..<12 {
            let (next, left) = turn.isMultiple(of: 2) ? (one, two) : (two, one)
            try app.dispatch("raise \(next)", activate: true)
            #expect(try await eventually { app.confirmedFocus == next && above(float, left) })
            #expect(above(next, float) && app.engine.selected == next)
            #expect(front() == pids[1])
        }

        // Two halves of different apps, behind a window that fills the screen.
        try app.selectProfile(.rectangle)
        for (id, action) in [(float, "left-half"), (one, "right-half"), (two, "maximize")] {
            try app.dispatch("snap \(action) --window-id \(id)", activate: false)
        }
        await app.writeTask?.value
        for together in [false, true] {
            try app.changeSnapping { choice in
                var options = choice.snapping
                options.together = together
                choice.snap = options
            }
            for id in [two, one] {
                try app.dispatch("raise \(id)", activate: true)
                #expect(try await eventually { app.confirmedFocus == id && above(id, id == one ? two : one) })
            }
            if together {
                #expect(try await eventually { above(float, two) })
            } else {
                try await Task.sleep(for: .milliseconds(200))
                #expect(above(two, float))
            }
        }
        #expect(app.lifting.intrusive.isEmpty && front() == pids[1])
        await app.shutDown()
        app.events.stop()
        app.hotkeys.stop()
    }

    @Test @MainActor func aSavedLayoutOpensTheAppItNeeds() async throws {
        try #require(Accessibility.trusted)
        let path = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        @MainActor final class Apps {
            var running: [(process: Process, bundle: String)] = []
            func start(_ path: String, as bundle: String) throws {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: path)
                process.standardInput = Pipe()
                try process.run()
                running.append((process, bundle))
            }
        }
        let apps = Apps()
        defer { for app in apps.running where app.process.isRunning { app.process.terminate() } }
        try apps.start(path, as: "one")
        let first = apps.running[0].process.processIdentifier
        for _ in 0..<80 where AXUIElement.application(first).windows?.count != 4 {
            try await Task.sleep(for: .milliseconds(25))
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let display = try #require(Display.connected().first)
        let app = try Controller(
            store: SettingsStore(directory: folder), support: folder,
            desktop: DesktopSource(
                displays: { [display] },
                applications: {
                    apps.running.map {
                        ApplicationInfo(
                            pid: $0.process.processIdentifier, name: $0.bundle, bundleID: $0.bundle,
                            launched: 1,
                            hidden: false)
                    }
                }, frontmost: { first }, activate: { _ in }))
        var opened: [String] = []
        app.desktop.open = { bundle in
            opened.append(bundle)
            try await Task.sleep(for: .milliseconds(500))
            try apps.start(path, as: bundle)
            for _ in 0..<20 {
                try await Task.sleep(for: .milliseconds(50))
                app.scheduleScan(.applications)
            }
        }
        app.start()
        func awake() -> Int { app.engine.tiles.filter { !$0.sleeping }.count }
        for _ in 0..<120 where awake() != 3 { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(300))
        var plan = WindowPlan(name: "Desk", targets: [PlanEntry(bundle: "one"), PlanEntry(bundle: "two")])
        plan.targets[0].placement = .init(anchor: .left, width: "50%", height: "100%")
        plan.targets[1].placement = .init(anchor: .right, width: "50%", height: "100%")
        try app.savePlan(plan)
        // A link never opens an app, and moves nothing without it.
        let before = app.engine.tiles.map(\.frame.rect)
        #expect(throws: (any Error).self) { try app.applyPlan(named: "Desk", activate: false, opens: false) }
        #expect(opened.isEmpty && app.engine.tiles.map(\.frame.rect) == before)
        try app.dispatch("window-plan Desk", activate: false)
        #expect(app.message == "Opening two…")
        for _ in 0..<150 where app.planTask != nil { try await Task.sleep(for: .milliseconds(40)) }
        await app.writeTask?.value
        #expect(opened == ["two"] && awake() == 6 && app.absentApps(in: plan).isEmpty)
        func placed(_ bundle: String, _ anchor: PlacementSpec) -> Bool {
            guard let area = app.engine.currentScreen?.area,
                let wanted = anchor.frame(in: area, original: area),
                let pid = apps.running.first(where: { $0.bundle == bundle })?.process.processIdentifier
            else { return false }
            return AXUIElement.application(pid).windows?.contains {
                $0.snapshot()?.rect.approximatelyEquals(wanted.rect, tolerance: 2) == true
            } == true
        }
        #expect(placed("one", plan.targets[0].placement) && placed("two", plan.targets[1].placement))
        await app.shutDown()
        app.events.stop()
        app.hotkeys.stop()
    }
}
