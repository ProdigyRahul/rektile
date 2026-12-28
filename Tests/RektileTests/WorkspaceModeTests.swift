import AppKit
import Testing

@testable import Rektile

extension AccessibilityTests {
    /// Exercise the non-digit main, resize and service keys against an
    /// accessory process created for this test. No global events are sent.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["REKTILE_VERIFY_NAVIGATION"] == "1"))
    @MainActor func nativeModeShortcuts() async throws {
        try #require(Accessibility.trusted)
        let profile = try AeroProfile.read(AeroProfile.personalURL())
        let fixture = Process()
        let executable = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        fixture.executableURL = URL(fileURLWithPath: executable)
        fixture.arguments = ["--select-first"]
        try fixture.run()
        defer {
            if fixture.isRunning { fixture.terminate() }
            fixture.waitUntilExit()
        }
        let pid = fixture.processIdentifier
        let ax = AXUIElement.application(pid)
        for _ in 0..<100 {
            if ax.windows?.count == 4 && ax.focusedWindow != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let physical = try #require(ax.windows?.filter(\.movableWindow))
        try #require(physical.count == 3)
        let process = ApplicationInfo(
            pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
        let screen = try #require(Display.connected().first)
        let display = Display(
            id: screen.id, name: "Test", bounds: screen.bounds,
            usable: screen.usable.insetBy(dx: 16, dy: 30), builtIn: true)
        let source = DesktopSource(
            displays: { [display] }, applications: { [process] }, frontmost: { pid },
            activate: { owner in #expect(owner == pid) })
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let app = try Controller(store: SettingsStore(directory: tmp), support: tmp, desktop: source)
        defer {
            app.events.stop()
            app.cancelPendingShortcuts()
        }
        try app.useProfile(InputProfile(keymap: .personal), imported: profile)
        let before = await app.server.scan(apps: [process], frontmost: pid, rules: [])
        let byID = try Dictionary(
            uniqueKeysWithValues: before.seen.map { item in
                let window = try #require(physical.first { $0.snapshot()?.rect == item.frame.rect })
                return (item.id, window)
            })
        // Enter the same waiting state as the installed app. Only this
        // test runner already has permission. The next poll should start
        // the isolated desktop without a prompt or a second request.
        if app.hasCompetitor {
            app.start()
        } else {
            app.waitForPermission()
            try #require(app.mode == .waiting && app.permissionTask != nil)
        }
        for _ in 0..<160 {
            if app.isLive && app.engine.visibleTiles.count == 3 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        await app.writeTask?.value
        try #require(app.isLive && app.permissionTask == nil && app.engine.visibleTiles.count == 3)
        let ids = app.engine.visibleTiles.map(\.id)
        let selected = ids[1]
        var hits = Set<String>()
        app.onBinding = { binding in hits.insert(binding.id) }

        func assertNativeFocus() throws -> CGRect {
            let active = try #require(ax.focusedWindow)
            let expected = try #require(byID[app.engine.selected])
            try #require(CFEqual(active, expected))
            let actual = try #require(expected.snapshot()?.rect)
            let frame = try #require(app.engine.selectedTile?.frame.rect)
            try #require(actual.approximatelyEquals(frame))
            return actual
        }
        func press(_ key: String, mode: String = "main") async throws {
            try #require(app.bindingMode == mode)
            let action = try #require(app.currentShortcuts.first { $0.keys == key })
            app.hotkeys.onBinding?(action)
            while let task = app.shortcutTask { await task.value }
            await app.writeTask?.value
            try #require(hits.contains(action.id))
        }
        func reset(vertical: Bool = false) async throws {
            try app.dispatch("raise \(selected)", activate: true)
            try app.dispatch(vertical ? "layout v_tiles" : "layout h_tiles", activate: true)
            try app.dispatch("balance-sizes", activate: true)
            await app.writeTask?.value
            try #require(app.engine.selected == selected)
            _ = try assertNativeFocus()
        }
        func service(_ key: String) async throws {
            try await press("alt+shift+semicolon")
            try await press(key, mode: "service")
            try #require(app.bindingMode == "main")
        }

        try await reset()
        try await press("alt+h")
        try #require(app.engine.selected == ids[0])
        _ = try assertNativeFocus()
        try await press("alt+l")
        try #require(app.engine.selected == selected)
        _ = try assertNativeFocus()
        try await press("alt+f")
        try #require(try assertNativeFocus().approximatelyEquals(display.usable))
        try await press("alt+f")
        _ = try assertNativeFocus()
        for key in ["alt+slash", "alt+slash", "alt+comma", "alt+comma", "alt+slash"] {
            try await press(key)
            _ = try assertNativeFocus()
        }
        try await reset()
        try await press("alt+shift+space")
        try #require(app.engine.selectedTile?.floating == true)
        _ = try assertNativeFocus()
        try await press("alt+shift+space")
        try #require(app.engine.selectedTile?.floating == false)

        for (key, change) in [("h", -50), ("l", 50), ("j", 50), ("k", -50), ("minus", -50), ("equal", 50)] {
            let vertical = key == "j" || key == "k"
            try await reset(vertical: vertical)
            let original = try assertNativeFocus()
            try await press("alt+r")
            try await press(key, mode: "resize")
            let current = try assertNativeFocus()
            let delta = vertical ? current.height - original.height : current.width - original.width
            try #require(abs(delta - CGFloat(change)) <= 1)
            try await press(change < 0 ? "return" : "escape", mode: "resize")
        }
        for key in ["minus", "equal"] {
            try await reset()
            let original = try assertNativeFocus()
            try await press("alt+" + key)
            let current = try assertNativeFocus()
            try #require(abs(abs(current.width - original.width) - 50) <= 1)
            try await service("b")
            try #require(try assertNativeFocus().approximatelyEquals(original))
        }
        for (key, opposite) in [("h", "l"), ("l", "h"), ("k", "j"), ("j", "k")] {
            try await reset(vertical: key == "j" || key == "k")
            let original = try assertNativeFocus()
            try await press("alt+shift+" + key)
            let moved = try assertNativeFocus()
            try #require(!moved.approximatelyEquals(original) && app.engine.selected == selected)
            try await press("alt+shift+" + opposite)
            try #require(try assertNativeFocus().approximatelyEquals(original))
            try await service(key)
            try #require(app.engine.groups.count == 1)
            _ = try assertNativeFocus()
            try await service("r")
            try #require(app.engine.groups.isEmpty)
            _ = try assertNativeFocus()
        }
        for key in ["return", "escape", "m", "c"] {
            try await service(key)
            try #require(app.input.keymap == .personal && app.engine.currentScreen?.id == display.id)
        }
        try await service("f")
        try #require(app.engine.selectedTile?.floating == true)
        try await service("f")
        try #require(app.engine.selectedTile?.floating == false)
        try await reset()

        // Only the three windows belonging to the child PID are admitted.
        // Service Backspace should leave the selected one and the excluded,
        // non-resizable window alone. The child's windows contain no data.
        try #require(fixture.isRunning && pid != getpid() && app.engine.tiles.count == 3)
        try #require(Set(app.labels.values.map(\.pid)) == [pid])
        try #require(Set(app.engine.tiles.map(\.id)) == Set(byID.keys))
        try await service("backspace")
        for _ in 0..<100 {
            if ax.windows?.count == 2 && app.engine.tiles.count == 1 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        try #require(ax.windows?.count == 2 && app.engine.visibleTiles.map(\.id) == [selected])
        _ = try assertNativeFocus()
        let expected = Set(profile.shortcuts.filter { $0.mode != "main" }.map(\.id))
        try #require(expected.isSubset(of: hits))
        print("Verified \(hits.count) distinct main, resize and service shortcuts in the native fixture.")
        await app.shutDown()
        let original = try #require(before.seen.first { $0.id == selected })
        let surviving = try #require(byID[selected]?.snapshot()?.rect)
        #expect(surviving.approximatelyEquals(original.frame.rect))
    }
}
