import AppKit
import Testing

@testable import Rektile

extension AccessibilityTests {
    /// Foreground discovery and activation are bound to this disposable
    /// process only. No global keys, system events, or title reads.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["REKTILE_VERIFY_NAVIGATION"] == "1"))
    @MainActor func personalWorkspaceTransfers() async throws {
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
        for _ in 0..<80 {
            if ax.windows?.count == 4 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        let physical = try #require(ax.windows?.filter(\.movableWindow))
        try #require(physical.count == 3)
        let process = ApplicationInfo(
            pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
        let physicalDisplay = try #require(Display.connected().first)
        let desk = Display(
            id: physicalDisplay.id, name: "Test", bounds: physicalDisplay.bounds,
            usable: physicalDisplay.usable.insetBy(dx: 15, dy: 24), builtIn: true)
        var emptySelections = 0
        let desktop = DesktopSource(
            focusEmptyWorkspace: { emptySelections += 1 },
            displays: { [desk] }, applications: { [process] }, frontmost: { pid },
            activate: { activated in #expect(activated == pid) })
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let app = try Controller(store: SettingsStore(directory: tmp), support: tmp, desktop: desktop)
        defer {
            app.events.stop()
            app.hotkeys.stop()
        }
        try app.useProfile(InputProfile(keymap: .personal), imported: profile, save: false)
        let before = await app.server.scan(apps: [process], frontmost: pid, rules: [])
        let byID = try Dictionary(
            uniqueKeysWithValues: before.seen.map { window in
                let element = try #require(physical.first { $0.snapshot()?.rect == window.frame.rect })
                return (window.id, element)
            })
        app.start()
        for _ in 0..<120 {
            if app.isLive && app.engine.tiles.count == 3 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        await app.writeTask?.value
        try #require(app.engine.visibleTiles.count == 3 && app.workspaceKey == "1")
        let id = app.engine.selected
        let subject = try #require(byID[id])
        var sends: [UInt64] = []
        var follows: [UInt64] = []
        var changes: [UInt64] = []
        var backs: [UInt64] = []
        func visible(_ element: AXUIElement) -> Bool {
            guard let current = element.snapshot(), !current.minimized else { return false }
            let intersection = physicalDisplay.bounds.intersection(current.rect)
            return !intersection.isNull && intersection.width > 8 && intersection.height > 8
        }
        func verify(_ name: String, count: Int, onSubject: Bool, verifyFocus: Bool = true) throws {
            try #require(app.workspaceKey == name)
            try #require(app.engine.visibleTiles.count == count)
            try #require(physical.filter(visible).count == count)
            try #require(visible(subject) == onSubject)
            if onSubject {
                try #require(app.engine.selected == id)
                let actual = try #require(subject.snapshot()?.rect)
                let expected = try #require(app.engine.selectedTile?.frame.rect)
                try #require(actual.approximatelyEquals(expected))
            }
            if verifyFocus && count > 0 {
                let selected = try #require(byID[app.engine.selected])
                let focused = try #require(ax.focusedWindow)
                try #require(CFEqual(focused, selected))
            }
        }
        func press(_ key: String) async throws {
            let shortcut = try #require(app.currentShortcuts.first { $0.keys == key })
            let begin = DispatchTime.now().uptimeNanoseconds
            app.hotkeys.onBinding?(shortcut)
            while let task = app.shortcutTask { await task.value }
            await app.writeTask?.value
            let elapsed = DispatchTime.now().uptimeNanoseconds - begin
            if key.hasPrefix("shift+") {
                sends.append(elapsed)
            } else if key.hasPrefix("ctrl+") {
                follows.append(elapsed)
            } else if key.hasPrefix("cmd+") {
                changes.append(elapsed)
            } else {
                backs.append(elapsed)
            }
        }
        for digit in [2, 3, 4, 5, 6, 7, 8, 9, 0, 1] {
            let destination = String(digit)
            let origin = digit == 1 ? "0" : "1"
            if app.workspaceKey != origin {
                try app.dispatch("move-app-to-workspace --focus-follows-window " + origin, activate: true)
                await app.writeTask?.value
            }
            try verify(origin, count: 3, onSubject: true, verifyFocus: false)
            try await press("shift+cmd+" + destination)
            try verify(origin, count: 2, onSubject: false)
            try await press("cmd+" + destination)
            try verify(destination, count: 1, onSubject: true)
            try await press("ctrl+cmd+" + origin)
            try verify(origin, count: 3, onSubject: true)
            try await press("ctrl+cmd+" + destination)
            try verify(destination, count: 1, onSubject: true)
            try await press("alt+tab")
            try verify(origin, count: 2, onSubject: false)
            try await press("alt+tab")
            try verify(destination, count: 1, onSubject: true)
            try await press("ctrl+cmd+" + origin)
            try verify(origin, count: 3, onSubject: true)
        }
        for (name, values) in [("send", sends), ("follow", follows), ("switch", changes), ("back", backs)] {
            print("Fixture \(name) nanoseconds " + values.map(String.init).joined(separator: ","))
        }
        // Regression checks below are outside the timed workload.
        try #require(emptySelections == 0)
        try await press("cmd+5")
        try verify("5", count: 0, onSubject: false)
        try #require(emptySelections == 1)
        try await Task.sleep(for: .milliseconds(365))
        app.scheduleScan(.focus, immediately: true)
        await app.refreshTask?.value
        await app.writeTask?.value
        try verify("5", count: 0, onSubject: false)
        try await press("alt+tab")
        try verify("0", count: 3, onSubject: true)
        try await press("cmd+5")
        app.scheduleScan(.activation(pid + 1), immediately: true)
        await app.refreshTask?.value
        await app.writeTask?.value
        try verify("5", count: 0, onSubject: false)
        app.scheduleScan(.activation(pid), immediately: true)
        await app.refreshTask?.value
        await app.writeTask?.value
        try verify("0", count: 3, onSubject: true)
        // The destination picker and workspace map use activate: false.
        try app.dispatch("move-node-to-workspace --focus-follows-window 9", activate: false)
        await app.writeTask?.value
        try verify("9", count: 1, onSubject: true)
        try app.dispatch("move-node-to-workspace 0", activate: false)
        await app.writeTask?.value
        try verify("9", count: 0, onSubject: false)
        app.selectWorkspace(try #require(app.engine.pages.first { app.engine.key($0) == "0" }))
        await app.writeTask?.value
        try verify("0", count: 3, onSubject: true)
        // Select a different window of the same process, then invoke the
        // Carbon callback before its asynchronous focus notice is delivered.
        let other = try #require(byID.keys.sorted().first { $0 != id })
        let element = try #require(byID[other])
        try #require(element.raise())
        let latest = try #require(ax.focusedWindow)
        try #require(CFEqual(latest, element))
        let follow = try #require(app.currentShortcuts.first { $0.keys == "ctrl+cmd+2" })
        app.hotkeys.onBinding?(follow)
        await app.shortcutTask?.value
        await app.writeTask?.value
        try #require(app.workspaceKey == "2" && app.engine.selected == other)
        try #require(visible(element) && !visible(subject))
        // No run-loop turn between these global callbacks.
        for key in ["ctrl+cmd+4", "ctrl+cmd+1", "shift+cmd+3", "cmd+3", "ctrl+cmd+0"] {
            let binding = try #require(app.currentShortcuts.first { $0.keys == key })
            app.hotkeys.onBinding?(binding)
        }
        while let task = app.shortcutTask { await task.value }
        await app.writeTask?.value
        try #require(app.workspaceKey == "0" && app.engine.selected == other)
        try #require(app.engine.visibleTiles.count == 3 && physical.allSatisfy(visible))
        let final = try #require(ax.focusedWindow)
        try #require(CFEqual(final, element))
        // An untracked dialog must never cause the previous managed
        // window to move, even when they share a PID.
        let excluded = try #require(ax.windows?.first { !$0.movableWindow })
        try #require(excluded.raise())
        let excludedFocus = try #require(ax.focusedWindow)
        try #require(CFEqual(excludedFocus, excluded))
        app.hotkeys.onBinding?(follow)
        while let task = app.shortcutTask { await task.value }
        await app.writeTask?.value
        try #require(app.workspaceKey == "0" && app.engine.visibleTiles.count == 3)
        try #require(physical.allSatisfy(visible))
        await app.shutDown()
        for item in before.seen {
            let restored = try #require(byID[item.id]?.snapshot()?.rect)
            #expect(restored.approximatelyEquals(item.frame.rect))
        }
        #expect(RecoveryJournal(url: tmp.appendingPathComponent("recovery.json")).read().isEmpty)
    }
}
