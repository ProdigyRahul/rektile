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
}
