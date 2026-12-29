import AppKit
import Testing
import os

@testable import Rektile

@Test func convertsCoordinatesRelativeToPrimaryDisplay() {
    let left = CGRect(x: -1920, y: -100, width: 1920, height: 1000)
    let upper = CGRect(x: 0, y: 900, width: 1400, height: 900)
    #expect(Display.accessibilityRect(left, primaryTop: 900).minY == 0)
    #expect(Display.accessibilityRect(left, primaryTop: 900).minX == -1920)
    #expect(Display.accessibilityRect(upper, primaryTop: 900).minY == -900)
}

/// Only the runner starts this process. Discovery is bound to its fresh
/// PID and never enumerates or modifies the user's applications.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["REKTILE_AX_TEST"] == "1"))
struct AccessibilityTests {
    @Test @MainActor func fixtureWindows() async throws {
        let executable = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        try #require(Accessibility.trusted, "Grant Accessibility to the test runner to use make test-ax.")
        let fixture = Process()
        fixture.executableURL = URL(fileURLWithPath: executable)
        try fixture.run()
        defer {
            if fixture.isRunning { fixture.terminate() }
            fixture.waitUntilExit()
        }
        let app = AXUIElement.application(fixture.processIdentifier)
        for _ in 0..<60 {
            if app.windows?.count == 4 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let windows = try #require(app.windows)
        #expect(windows.count == 4)
        let movable = windows.filter(\.movableWindow)
        try #require(movable.count == 3)
        let window = try #require(movable.first)
        let echo = FrameWrites()
        echo.begin(window)
        #expect(echo.contains(window))
        #expect(!echo.contains(movable[1]))
        echo.begin(movable[1])
        echo.end(window)
        #expect(echo.contains(movable[1]))
        #expect(!echo.contains(window))
        let initial = try #require(window.snapshot())
        let target = CGRect(x: 100, y: 120, width: 440, height: 310)
        #expect(window.place(target, from: initial.rect))
        try await Task.sleep(for: .milliseconds(80))
        let moved = try #require(window.snapshot())
        #expect(moved.rect.approximatelyEquals(target))
        #expect(window.place(initial.rect, from: moved.rect))
        try await Task.sleep(for: .milliseconds(80))
        #expect(window.snapshot()?.rect.approximatelyEquals(initial.rect) == true)

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let journal = RecoveryJournal(url: directory.appendingPathComponent("recovery.json"))
        let server = WindowServer(journal: journal)
        let pid = fixture.processIdentifier
        let info = ApplicationInfo(pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
        let display = try #require(Display.connected().first)
        let usable = display.usable
        let area = CGRect(
            x: usable.minX + 20, y: usable.minY + 30, width: min(1000, usable.width - 40),
            height: min(660, usable.height - 60))
        // Growing an existing window at the bottom must retain the full
        // requested height. Exercise both the same-column and full-width
        // placement paths on the real visible display.
        let bottomHeight = floor(usable.height / 2)
        for width in [floor(usable.width / 2), usable.width] {
            let small = CGRect(
                x: usable.minX + 41, y: usable.minY + 58, width: 461, height: min(285, bottomHeight - 20))
            let lower = CGRect(
                x: usable.minX, y: usable.maxY - bottomHeight, width: width, height: bottomHeight)
            let actual = try #require(window.snapshot()?.rect)
            try #require(window.place(small, from: actual))
            let starting = try #require(window.snapshot()?.rect)
            try #require(window.place(lower, from: starting, visible: usable))
            try await Task.sleep(for: .milliseconds(35))
            let end = try #require(window.snapshot()?.rect)
            #expect(end == lower)
            try #require(window.place(initial.rect, from: end))
        }
        // A column becoming a wide bottom row must not pick up the Dock
        // height, and the reverse placement must recover full height.
        let column = CGRect(
            x: usable.midX.rounded(), y: usable.minY,
            width: floor(usable.width / 2), height: usable.height)
        let height = max(64, floor(usable.height / 12))
        let row = CGRect(x: usable.minX, y: usable.maxY - height, width: usable.width, height: height)
        try #require(window.place(column, from: initial.rect, visible: usable))
        let firstColumn = try #require(window.snapshot())
        window.requestTile(row, from: firstColumn.rect, in: usable)
        let bottomRow = try #require(window.settleTile(row, at: window.snapshot(), in: usable))
        #expect(bottomRow.rect.approximatelyEquals(row))
        window.requestTile(column, from: bottomRow.rect, in: usable)
        let restoredColumn = try #require(window.settleTile(column, at: window.snapshot(), in: usable))
        #expect(restoredColumn.rect.approximatelyEquals(column))
        try #require(window.place(initial.rect, from: restoredColumn.rect))
        // Go from every tile to every other one, plus a parked corner. The
        // order of requests differs, but the final frame must not.
        let (half, tall) = (floor(usable.width / 2), floor(usable.height / 2))
        let stops = [
            usable, CGRect(x: usable.minX, y: usable.minY, width: half, height: usable.height),
            CGRect(x: usable.minX + half, y: usable.minY, width: half, height: usable.height),
            CGRect(x: usable.minX, y: usable.minY, width: usable.width, height: tall),
            CGRect(x: usable.minX, y: usable.maxY - tall, width: usable.width, height: tall),
            CGRect(x: usable.minX, y: usable.minY, width: half, height: tall),
            CGRect(x: usable.maxX - half, y: usable.maxY - tall, width: half, height: tall),
            usable.insetBy(dx: 150, dy: 120),
        ]
        for start in stops {
            for target in stops where target != start {
                for parked in [false, true] {
                    try #require(window.place(start, from: #require(window.snapshot()?.rect), visible: usable))
                    if parked { window.position(CGPoint(x: display.bounds.maxX - 1, y: usable.maxY - 32)) }
                    let actual = try #require(window.snapshot()?.rect)
                    try #require(parked || actual.approximatelyEquals(start))
                    #expect(window.place(target, from: actual, visible: usable))
                    let placed = try #require(window.snapshot()?.rect)
                    #expect(placed.approximatelyEquals(target), "\(start) → \(target), parked: \(parked)")
                }
            }
        }
        try #require(window.place(initial.rect, from: #require(window.snapshot()?.rect)))
        let layoutDisplay = Display(id: display.id, name: "Test", bounds: display.bounds, usable: area)
        // A failed preflight must leave outgoing windows visible and
        // untouched. A regular file cannot serve as a journal directory.
        let obstacle = directory.appendingPathComponent("file")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data().write(to: obstacle)
        let blocked = WindowServer(
            journal: RecoveryJournal(url: obstacle.appendingPathComponent("recovery.json")))
        let initialScan = await blocked.scan(apps: [info], frontmost: nil, rules: [])
        var guarded = Engine()
        let initialID = try #require(initialScan.seen.first?.id)
        try guarded.observe(initialScan.seen, areas: [layoutDisplay.workArea], active: initialID)
        try guarded.execute("workspace 2")
        let rejected = await blocked.apply(guarded, displays: [layoutDisplay], focus: true)
        #expect(rejected.recoveryError && rejected.journalWrites == 0 && rejected.focusPID == nil)
        for item in initialScan.seen {
            #expect(movable.contains { $0.snapshot()?.rect.approximatelyEquals(item.frame.rect) == true })
        }
        let scanned = await server.scan(apps: [info], frontmost: nil, rules: [])
        try #require(scanned.seen.count == 3)
        let firstID = try #require(scanned.seen.first?.id)
        var model = Engine()
        try model.observe(scanned.seen, areas: [layoutDisplay.workArea], active: firstID)
        let report = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(report.refused.isEmpty)
        try await Task.sleep(for: .milliseconds(80))
        for element in movable {
            let frame = try #require(element.snapshot()?.rect)
            #expect(model.tiles.contains { $0.frame.rect.approximatelyEquals(frame) })
        }
        let repeated = await server.scan(apps: [info], frontmost: nil, rules: [])
        #expect(Set(repeated.labels.keys) == Set(scanned.labels.keys))
        try model.execute("layout columns")
        let constrained = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(constrained.limitsChanged)
        let measured = await server.scan(apps: [info], frontmost: nil, rules: [])
        #expect(measured.seen.contains { $0.min_width == 400 })
        try model.observe(measured.seen, areas: [layoutDisplay.workArea])
        let fitted = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(!fitted.limitsChanged)
        #expect(model.effective == .columns)
        for element in movable {
            let frame = try #require(element.snapshot()?.rect)
            #expect(model.tiles.contains { $0.frame.rect.approximatelyEquals(frame) })
        }
        try model.execute("layout tall")
        var samples: [UInt64] = []
        for i in 0..<17 {
            let start = DispatchTime.now().uptimeNanoseconds
            try model.execute("ratio \(i.isMultiple(of: 2) ? 43 : 54)")
            let placed = await server.apply(model, displays: [layoutDisplay], focus: false)
            samples.append(DispatchTime.now().uptimeNanoseconds - start)
            #expect(placed.refused.isEmpty)
        }
        print("Median time to change a split across 3 AppKit windows: \(samples.sorted()[8] / 1000) µs")
        try model.execute("send 2")
        let sent = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(sent.refused.isEmpty)
        #expect(!sent.recoveryError)
        #expect(journal.read().count == 1)
        #expect(
            journal.read().allSatisfy { marker in
                movable.contains { $0.snapshot()?.rect.approximatelyEquals(marker.parked) == true }
            })
        #expect(sent.journalWrites == 1)
        let unchanged = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(unchanged.journalWrites == 0)
        try model.execute("workspace 2")
        let switched = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(switched.refused.isEmpty)
        #expect(journal.read().count == 2)
        #expect(switched.journalWrites == 1)
        try await Task.sleep(for: .milliseconds(100))
        let visible = movable.filter { win in
            guard let s = win.snapshot() else { return false }
            return !s.minimized && s.rect.intersects(area)
        }
        #expect(visible.count == 1)
        let selected = try #require(model.selectedTile)
        #expect(visible.first?.snapshot()?.rect.approximatelyEquals(selected.frame.rect) == true)
        try model.execute("workspace back")
        _ = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(journal.read().count == 1)

        // Simulate losing the first connection before a shutdown.
        let reopened = WindowServer(journal: journal)
        let afterCrash = await reopened.scan(apps: [info], frontmost: nil, rules: [])
        #expect(afterCrash.seen.count == 3)
        #expect(journal.read().isEmpty)
        #expect(afterCrash.seen.allSatisfy { $0.frame.rect.intersects(display.bounds) })
        let refused = await server.restore()
        #expect(refused.isEmpty)
        try await Task.sleep(for: .milliseconds(80))
        for element in movable {
            let frame = try #require(element.snapshot()?.rect)
            #expect(scanned.seen.contains { $0.frame.rect.approximatelyEquals(frame) })
        }

        // A fresh manual session has no learned limits yet. One AppKit
        // window enforces 400 pt. Allocate the remaining space to its
        // neighbors without moving to the next repeated-press layout.
        let placements = WindowServer(journal: journal)
        let manual = await placements.scan(apps: [info], frontmost: nil, rules: [])
        var grid = Engine()
        grid.policy.manual = true
        grid.session.margin = 0
        grid.session.gap = 0
        try grid.observe(manual.seen, areas: [layoutDisplay.workArea], active: manual.seen[0].id)
        try grid.execute("snap tile-columns")
        let firstAttempt = await placements.apply(grid, displays: [layoutDisplay], focus: false)
        #expect(firstAttempt.limitsChanged)
        let constrainedWindows = await placements.scan(apps: [info], frontmost: nil, rules: [])
        try grid.observe(constrainedWindows.seen, areas: [layoutDisplay.workArea])
        let finalAttempt = await placements.apply(grid, displays: [layoutDisplay], focus: false)
        #expect(finalAttempt.refused.isEmpty)
        #expect(!finalAttempt.limitsChanged)
        let frames = grid.visibleTiles.map { $0.frame.rect }.sorted { $0.minX < $1.minX }
        try #require(frames.count == 3)
        #expect(frames.contains { $0.width == 400 })
        #expect(frames[0].maxX == frames[1].minX && frames[1].maxX == frames[2].minX)
        #expect(frames[2].maxX == area.maxX)
        for element in movable {
            let observed = try #require(element.snapshot()?.rect)
            #expect(frames.contains { $0.approximatelyEquals(observed) })
        }
        #expect(await placements.restore(keepIdentities: true).isEmpty)
        let restored = try #require(window.snapshot()?.rect)
        let userMoved = restored.offsetBy(dx: 73, dy: 21)
        let first = try #require(manual.seen.first { $0.frame.rect.approximatelyEquals(restored) })
        #expect(window.place(userMoved, from: restored))
        let rejoined = await placements.scan(apps: [info], frontmost: nil, rules: [])
        let movedEntry = try #require(rejoined.seen.first { $0.id == first.id })
        #expect(movedEntry.frame.rect.approximatelyEquals(userMoved))
        for other in rejoined.seen where other.id != first.id {
            let expected = try #require(grid.tiles.first { $0.id == other.id })
            #expect(other.frame.rect.approximatelyEquals(expected.frame.rect))
        }
        #expect(await placements.restore().isEmpty)
        #expect(window.place(restored, from: userMoved))
    }
}

extension AccessibilityTests {
    @MainActor private func eventually(_ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let until = clock.now.advanced(by: .seconds(2))
        while !condition(), clock.now < until { try await Task.sleep(for: .milliseconds(30)) }
        try #require(condition())
    }

    @Test @MainActor func eventDrivenSession() async throws {
        let executable = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        try #require(Accessibility.trusted)
        let fixture = Process()
        let input = Pipe()
        fixture.standardInput = input
        fixture.executableURL = URL(fileURLWithPath: executable)
        try fixture.run()
        defer {
            if fixture.isRunning { fixture.terminate() }
            fixture.waitUntilExit()
        }
        let pid = fixture.processIdentifier
        let application = AXUIElement.application(pid)
        try await eventually { application.windows?.count == 4 }
        let info = ApplicationInfo(pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
        let display = try #require(Display.connected().first)
        let visible = display.usable.insetBy(dx: 40, dy: 60)
        let area = Display(id: display.id, name: "Test", bounds: display.bounds, usable: visible)
        var screenReads = 0
        var appReads = 0
        let desktop = DesktopSource(
            displays: {
                screenReads += 1
                return [area]
            },
            applications: {
                appReads += 1
                return [info]
            }, frontmost: { nil }, activate: { _ in })
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        let defaults = try ResolvedSettings.defaults()
        var config = defaults.config
        config.bindings = defaults.shortcuts.map { KeyOverride(command: $0.command, keys: "off") }
        try store.save(config)
        let controller = try Controller(store: store, support: directory, desktop: desktop)
        defer {
            controller.events.stop()
            controller.hotkeys.stop()
        }
        let originals = application.windows?.filter(\.movableWindow).compactMap { $0.snapshot()?.rect } ?? []
        try #require(originals.count == 3)
        controller.start()
        try await eventually { controller.isLive && controller.engine.tiles.count == 3 }
        #expect(controller.preview.windows.seen.isEmpty)
        await controller.writeTask?.value
        try #require(controller.conflicts.isEmpty)
        try controller.dispatch("layout grid", activate: false)
        await controller.writeTask?.value
        try input.fileHandleForWriting.write(contentsOf: Data("+".utf8))
        try await eventually { controller.engine.visibleTiles.count == 4 }
        try input.fileHandleForWriting.write(contentsOf: Data("-".utf8))
        try await eventually { controller.engine.visibleTiles.count == 3 }
        try input.fileHandleForWriting.write(contentsOf: Data("m".utf8))
        try await eventually { controller.engine.visibleTiles.count == 2 }
        #expect(controller.engine.tiles.count == 3)
        try input.fileHandleForWriting.write(contentsOf: Data("u".utf8))
        try await eventually { controller.engine.visibleTiles.count == 3 }
        for _ in 0..<5 {
            try controller.dispatch("workspace 2", activate: false)
            try controller.dispatch("workspace 1", activate: false)
        }
        await controller.writeTask?.value
        #expect(controller.engine.page == 1)
        #expect(controller.engine.visibleTiles.count == 3)
        let sentID = controller.engine.selected
        try controller.dispatch("send 2", activate: false)
        await controller.writeTask?.value
        controller.pause()
        try await eventually { !controller.busy }
        #expect(controller.mode == .paused)
        #expect(!controller.isPreview)
        #expect(controller.engine.tiles.first { $0.id == sentID }?.page == 2)
        controller.start()
        await controller.refreshTask?.value
        await controller.writeTask?.value
        #expect(controller.engine.visibleTiles.count == 2)
        try controller.dispatch("workspace 2", activate: false)
        await controller.writeTask?.value
        #expect(controller.engine.selected == sentID)
        #expect(controller.engine.visibleTiles.count == 1)
        // Isolate the scan coalescer from additional OS notifications. A
        // scan observes the application again, so stopping is not enough.
        controller.events.stop()
        controller.events.change = nil
        controller.scheduleScan(.structure, immediately: true)
        await controller.refreshTask?.value
        await controller.writeTask?.value
        let counts = (screenReads, appReads)
        controller.scheduleScan(.frame)
        let pending = try #require(controller.refreshTask)
        for _ in 0..<12 { controller.scheduleScan(.frame) }
        #expect(controller.refreshTask == pending && !pending.isCancelled)
        await controller.refreshTask?.value
        #expect(controller.scanDeadline == nil)
        await controller.writeTask?.value
        #expect(screenReads == counts.0 && appReads == counts.1)
        controller.scheduleScan(.screens)
        controller.scheduleScan(.frame)
        await controller.refreshTask?.value
        await controller.writeTask?.value
        #expect(screenReads == counts.0 + 1 && appReads == counts.1 + 1)
        // The windows are where they were, so an open control window rests.
        let redraws = OSAllocatedUnfairLock(initialState: 0)
        withObservationTracking {
            _ = (controller.engine, controller.displays, controller.history)
        } onChange: {
            redraws.withLock { $0 += 1 }
        }
        controller.scheduleScan(.structure)
        await controller.refreshTask?.value
        #expect(redraws.withLock { $0 } == 0)
        // Window events and most repairs reuse the application list. The
        // first repair after a change and every eighth one read it again.
        // Three without news in a row are enough until then.
        func reads(_ reason: DesktopEvents.Reason) async -> [Int] {
            let before = (screenReads, appReads)
            controller.scheduleScan(reason)
            await controller.refreshTask?.value
            await controller.writeTask?.value
            return [screenReads - before.0, appReads - before.1]
        }
        #expect(await reads(.structure) == [1, 0])
        #expect(await reads(.applications) == [1, 1])
        for tick in 1...9 {
            let due = tick <= 3 || tick == 8
            #expect(await reads(.periodic) == [due ? 1 : 0, tick == 1 || tick == 8 ? 1 : 0], "\(tick)")
        }
        // A pending application refresh survives a later event.
        controller.scheduleScan(.applications)
        #expect(await reads(.structure) == [1, 1])
        // A late placement cannot undo a pause or restore.
        for _ in 0..<12 {
            try controller.dispatch("workspace 1", activate: false)
            try controller.dispatch("workspace 2", activate: false)
        }
        controller.pause()
        try await eventually { !controller.busy }
        await controller.shutDown()
        for element in application.windows?.filter(\.movableWindow) ?? [] {
            let frame = try #require(element.snapshot()?.rect)
            #expect(originals.contains { $0.approximatelyEquals(frame) })
        }
    }
}

extension AccessibilityTests {
    @Test @MainActor func namedWorkspacesAndManualActionsOnRealWindows() async throws {
        let executable = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        try #require(Accessibility.trusted)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        let input = Pipe()
        process.standardInput = input
        try process.run()
        defer {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }
        let pid = process.processIdentifier
        let application = AXUIElement.application(pid)
        try await eventually { application.windows?.count == 4 }
        let windows = try #require(application.windows).filter(\.movableWindow)
        let initial = windows.compactMap { $0.snapshot()?.rect }
        try #require(initial.count == 3)
        let info = ApplicationInfo(pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
        let display = try #require(Display.connected().first)
        let area = Display(
            id: display.id, name: "Fixture display", bounds: display.bounds,
            usable: display.usable.insetBy(dx: 32, dy: 48), builtIn: true)
        let desktop = DesktopSource(
            displays: { [area] }, applications: { [info] }, frontmost: { nil },
            activate: { _ in })
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let manager = try Controller(store: SettingsStore(directory: folder), support: folder, desktop: desktop)
        defer {
            manager.events.stop()
            manager.hotkeys.stop()
        }
        let config = """
            persistent-workspaces = ["1", "2", "0"]
            gaps.inner.horizontal = 8
            gaps.inner.vertical = 8
            gaps.outer.top = 8
            gaps.outer.bottom = 8
            [mode.main.binding]
            cmd-0 = "workspace 0"
            cmd-shift-0 = "move-node-to-workspace 0"
            ctrl-cmd-1 = "move-node-to-workspace --focus-follows-window 1"
            alt-tab = "workspace-back-and-forth"
            alt-r = "mode resize"
            [mode.resize.binding]
            l = "resize width +50"
            esc = "mode main"
            """
        try manager.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(config.utf8)), save: false)
        manager.start()
        try await eventually { manager.engine.visibleTiles.count == 3 }
        await manager.writeTask?.value
        func press(_ keys: String) async throws {
            let key = try #require(manager.currentShortcuts.first { $0.keys == keys })
            try manager.invoke(key, activate: false)
            await manager.writeTask?.value
        }
        func apply(_ action: String) async throws {
            try manager.dispatch(action, activate: false)
            await manager.writeTask?.value
        }
        func visible() -> [CGRect] {
            windows.compactMap { window in
                guard let item = window.snapshot(), !item.minimized else { return nil }
                let area = display.bounds.intersection(item.rect)
                guard !area.isNull, area.width > 8, area.height > 8 else { return nil }
                return item.rect
            }
        }
        let id = manager.engine.selected
        try await press("shift+cmd+0")
        try await eventually { visible().count == 2 }
        #expect(manager.workspaceKey == "1")
        try await press("cmd+0")
        try await eventually { visible().count == 1 }
        #expect(manager.engine.selected == id)
        try await press("ctrl+cmd+1")
        try await eventually { visible().count == 3 }
        #expect(manager.workspaceKey == "1")
        try await press("alt+r")
        try await press("l")
        try await press("escape")
        #expect(manager.bindingMode == "main")
        try await apply("move-app-to-workspace --focus-follows-window 2")
        #expect(manager.workspaceKey == "2")
        #expect(manager.engine.visibleTiles.count == 3)
        try await apply("snap left-half")
        let left = try #require(manager.engine.selectedTile?.frame.rect)
        try await eventually { visible().contains { $0.approximatelyEquals(left) } }
        try await apply("snap right-half")
        let right = try #require(manager.engine.selectedTile?.frame.rect)
        try await eventually { visible().contains { $0.approximatelyEquals(right) } }
        #expect(left.maxX + 8 == right.minX)
        manager.pause()
        try await eventually { !manager.busy }
        #expect(visible().count == initial.count)
        for frame in visible() { #expect(initial.contains { $0.approximatelyEquals(frame) }) }
        manager.start()
        await manager.refreshTask?.value
        await manager.writeTask?.value
        #expect(manager.engine.selected == id)
        #expect(manager.engine.selectedTile?.frame.rect == right)
        #expect(visible().contains { $0.approximatelyEquals(right) })
        let resumed = await manager.server.scan(apps: [info], frontmost: nil, rules: [])
        #expect(resumed.seen.first { $0.id == id }?.frame.rect.approximatelyEquals(right) == true)
        try await apply("snap restore")
        #expect(manager.engine.selectedTile?.floating == false)
        try await press("alt+tab")
        try await eventually { visible().isEmpty }
        try await press("alt+tab")
        try await eventually { visible().count == 3 }
        // The same disposable process exercises the hidden-window path for
        // tabs, scrolling columns, pins and the scratch overlay. This
        // DesktopSource cannot register global keys or pointer handlers.
        try manager.selectProfile(.omarchy)
        await manager.writeTask?.value
        try await apply("layout columns")
        try await apply("focus --dfs-index 0")
        try await apply("group join right")
        try await eventually { visible().count == 2 }
        #expect(manager.engine.groupMembers.count == 2)
        let groupSelection = manager.engine.selected
        try await apply("group focus next")
        try await eventually { visible().count == 2 }
        #expect(manager.engine.selected != groupSelection)
        try await apply("group leave")
        try await eventually { visible().count == 3 }
        try await apply("scrolling on")
        try await eventually { visible().count == 2 }
        try await apply("scrolling wider")
        try await eventually { visible().count == 1 }
        try await apply("scrolling off")
        try await eventually { visible().count == 3 }
        try await apply("scratchpad move")
        try await eventually { visible().count == 2 }
        try await apply("workspace 5")
        try await apply("scratchpad toggle")
        try await eventually { visible().count == 1 }
        try await apply("scratchpad restore")
        try await apply("pin")
        try await apply("workspace 6")
        try await eventually { visible().count == 1 }
        #expect(manager.engine.selectedTile?.state.layer == 1)
        try await apply("pin")
        let target = manager.engine.selected
        try await apply("macos-native-minimize --window-id \(target)")
        try await eventually { windows.contains { $0.snapshot()?.minimized == true } }
        for window in windows where window.snapshot()?.minimized == true {
            #expect(window.setFlag(kAXMinimizedAttribute, false))
        }
        try await eventually { !windows.contains { $0.snapshot()?.minimized == true } }
        manager.pause()
        try await eventually { !manager.busy }
        await manager.shutDown()
        for frame in visible() { #expect(initial.contains { $0.approximatelyEquals(frame) }) }
        #expect(visible().count == initial.count)
    }
}
