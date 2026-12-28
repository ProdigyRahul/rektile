import AppKit
import Testing

@testable import Rektile

extension AccessibilityTests {
    /// Two independent, disposable AppKit processes. Each owns two windows.
    /// Keep activation inside the test's desktop boundary and check the
    /// focused AX window of the selected process after every keypress.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["REKTILE_VERIFY_NAVIGATION"] == "1"))
    @MainActor func twoApplicationTransfers() async throws {
        try #require(Accessibility.trusted)
        let profile = try AeroProfile.read(AeroProfile.personalURL())
        let executable = try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"])
        var children: [Process] = []
        defer {
            for child in children {
                if child.isRunning { child.terminate() }
                child.waitUntilExit()
            }
        }
        var elements: [pid_t: [AXUIElement]] = [:]
        for _ in 0...1 {
            let child = Process()
            child.executableURL = URL(fileURLWithPath: executable)
            child.arguments = ["--pair", "--select-first"]
            try child.run()
            children.append(child)
            let pid = child.processIdentifier
            let application = AXUIElement.application(pid)
            for _ in 0..<100 {
                if application.windows?.count == 2 && application.focusedWindow != nil { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            let windows = try #require(application.windows?.filter(\.movableWindow))
            try #require(windows.count == 2)
            elements[pid] = windows
        }
        let owners = children.enumerated().map { index, child in
            ApplicationInfo(
                pid: child.processIdentifier, name: "Fixture", bundleID: "fixture.\(index)", launched: 1,
                hidden: false)
        }
        let firstPID = owners[0].pid
        let otherPID = owners[1].pid
        var foreground = firstPID
        let physical = try #require(Display.connected().first)
        let display = Display(
            id: physical.id, name: "Test", bounds: physical.bounds,
            usable: physical.usable.insetBy(dx: 22, dy: 34), builtIn: true)
        var connected = [display]
        let desktop = DesktopSource(
            displays: { connected }, applications: { owners }, frontmost: { foreground },
            activate: { pid in
                #expect(pid == firstPID || pid == otherPID)
                foreground = pid
            })
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = try Controller(
            store: SettingsStore(directory: directory), support: directory, desktop: desktop)
        defer {
            app.events.stop()
            app.cancelPendingShortcuts()
        }
        try app.useProfile(InputProfile(keymap: .personal), imported: profile, save: false)
        let before = await app.server.scan(apps: owners, frontmost: firstPID, rules: [])
        let byID = try Dictionary(
            uniqueKeysWithValues: before.seen.map { window in
                let pid = try #require(before.labels[window.id]?.pid)
                let ax = try #require(elements[pid]?.first { $0.snapshot()?.rect == window.frame.rect })
                return (window.id, ax)
            })
        try #require(byID.count == 4)
        app.start()
        for _ in 0..<120 {
            if app.engine.visibleTiles.count == 4 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        await app.writeTask?.value
        try #require(app.isLive && app.engine.visibleTiles.count == 4)
        let subject = app.engine.selected
        let first = before.seen.filter { $0.app == UInt32(firstPID) }.map(\.id)
        let second = before.seen.filter { $0.app == UInt32(otherPID) }.map(\.id)
        try #require(first.contains(subject) && first.count == 2 && second.count == 2)
        let peer = try #require(first.first { $0 != subject })
        let resident = second[0]
        let neighbor = second[1]
        let journal = RecoveryJournal(url: directory.appendingPathComponent("recovery.json"))

        func check(_ page: String, selected: UInt64, visible: Set<UInt64>) throws {
            try #require(app.workspaceKey == page && app.engine.selected == selected)
            try #require(Set(app.engine.visibleTiles.map(\.id)) == visible)
            try #require(app.labels[selected]?.pid == foreground)
            let requested = try #require(byID[selected])
            let actual = try #require(AXUIElement.application(foreground).focusedWindow)
            try #require(CFEqual(requested, actual))
            for (id, element) in byID {
                let state = try #require(element.snapshot())
                let part = physical.bounds.intersection(state.rect)
                let shown = !state.minimized && !part.isNull && part.width > 8 && part.height > 8
                try #require(shown == visible.contains(id))
                if shown {
                    let plan = try #require(app.engine.tiles.first { $0.id == id })
                    try #require(state.rect.approximatelyEquals(plan.frame.rect))
                }
            }
            try #require(journal.read().count == byID.count - visible.count)
        }
        let bindings = Dictionary(uniqueKeysWithValues: app.currentShortcuts.map { ($0.keys, $0) })
        func press(_ key: String) async throws {
            let binding = try #require(bindings[key])
            app.hotkeys.onBinding?(binding)
            while let task = app.shortcutTask { await task.value }
            await app.writeTask?.value
        }
        var trips = 0
        for floating in [false, true] {
            if app.engine.selectedTile?.floating != floating { try await press("alt+shift+space") }
            try #require(app.engine.selectedTile?.floating == floating)
            for from in profile.names {
                for to in profile.names where from != to {
                    // Divide both apps across two pages. A silent transfer
                    // now leaves only the *other* app on the source page.
                    try app.dispatch(
                        "move-app-to-workspace --window-id \(subject) --focus-follows-window -- \(from)",
                        activate: true)
                    try app.dispatch("move-app-to-workspace --window-id \(neighbor) -- \(to)", activate: true)
                    try app.dispatch("move-node-to-workspace --window-id \(peer) -- \(to)", activate: true)
                    try app.dispatch(
                        "move-node-to-workspace --window-id \(resident) -- \(from)", activate: true)
                    await app.writeTask?.value
                    try check(from, selected: subject, visible: [subject, resident])
                    try await press("shift+cmd+" + to)
                    try check(from, selected: resident, visible: [resident])
                    try await press("cmd+" + to)
                    try check(to, selected: subject, visible: [subject, peer, neighbor])
                    try await press("ctrl+cmd+" + from)
                    try check(from, selected: subject, visible: [subject, resident])
                    try await press("ctrl+cmd+" + to)
                    try check(to, selected: subject, visible: [subject, peer, neighbor])
                    try await press("alt+tab")
                    try check(from, selected: resident, visible: [resident])
                    try await press("alt+tab")
                    try check(to, selected: subject, visible: [subject, peer, neighbor])
                    try await press("ctrl+cmd+" + from)
                    try check(from, selected: subject, visible: [subject, resident])
                    try app.dispatch("move-app-to-workspace --focus-follows-window -- \(from)", activate: false)
                    await app.writeTask?.value
                    try check(from, selected: subject, visible: [subject, peer, resident])
                    try app.dispatch("move-app-to-workspace --focus-follows-window -- \(to)", activate: false)
                    await app.writeTask?.value
                    try check(to, selected: subject, visible: [subject, peer, neighbor])
                    try #require(app.engine.selectedTile?.floating == floating)
                    trips += 1
                }
            }
        }
        #expect(trips == 180)

        // Split one real screen into two AX work areas, both side by side
        // and stacked. Window moves are real, display geometry is simulated.
        app.events.stop()
        app.events.change = nil
        // A second app switch can arrive while the first placement is
        // still waiting on AX. The newer activation should win.
        let previousPage = app.workspaceKey
        try app.dispatch("raise \(resident)", activate: true)
        foreground = firstPID
        app.scheduleScan(.activation(firstPID), immediately: true)
        await app.refreshTask?.value
        await app.writeTask?.value
        try #require(foreground == firstPID && app.workspaceKey == previousPage)
        try #require(app.engine.selected == subject)
        if app.engine.selectedTile?.floating == true { try await press("alt+shift+space") }
        func refreshDisplays() async {
            app.scheduleScan(.screens, immediately: true)
            await app.refreshTask?.value
            await app.writeTask?.value
        }
        func verifyDisplay(_ expected: UInt64, selected: UInt64) throws {
            try #require(app.engine.currentScreen?.id == expected)
            try #require(app.engine.selected == selected)
            try #require(app.labels[selected]?.pid == foreground)
            let target = try #require(byID[selected])
            let actual = try #require(AXUIElement.application(foreground).focusedWindow)
            try #require(CFEqual(actual, target))
            for tile in app.engine.tiles {
                let element = try #require(byID[tile.id])
                let state = try #require(element.snapshot())
                if let screen = app.engine.screens.first(where: { $0.page == tile.page }) {
                    try #require(!state.minimized && state.rect.approximatelyEquals(tile.frame.rect))
                    try #require(screen.area.rect.insetBy(dx: -1, dy: -1).contains(state.rect))
                } else {
                    let part = physical.bounds.intersection(state.rect)
                    try #require(state.minimized || part.isNull || part.width <= 8 || part.height <= 8)
                }
            }
        }
        for vertical in [false, true] {
            let forward = vertical ? "j" : "l"
            let reverse = vertical ? "k" : "h"
            let span = vertical ? physical.bounds.height : physical.bounds.width
            let halves = physical.bounds.divided(
                atDistance: floor(span / 2), from: vertical ? .minYEdge : .minXEdge)
            let home = Display(
                id: 1, name: "First", bounds: halves.slice,
                usable: halves.slice.intersection(display.usable).insetBy(dx: 4, dy: 4), builtIn: true)
            let away = Display(
                id: 2, name: "Second", bounds: halves.remainder,
                usable: halves.remainder.intersection(display.usable).insetBy(dx: 4, dy: 4))
            try app.dispatch(
                "move-app-to-workspace --window-id \(subject) --focus-follows-window -- 1", activate: true)
            await app.writeTask?.value
            connected = [home, away]
            await refreshDisplays()
            try #require(app.engine.currentScreen?.id == home.id)
            let remote = try #require(app.engine.screens.first { $0.id == away.id })
            try app.dispatch(
                "move-app-to-workspace --window-id \(neighbor) -- " + app.engine.key(remote.page),
                activate: true)
            await app.writeTask?.value
            try verifyDisplay(home.id, selected: subject)
            try await press("ctrl+alt+" + forward)
            try verifyDisplay(away.id, selected: neighbor)
            try await press("ctrl+alt+" + reverse)
            try verifyDisplay(home.id, selected: subject)
            try await press("ctrl+alt+shift+" + forward)
            try verifyDisplay(away.id, selected: subject)
            try await press("ctrl+alt+shift+" + reverse)
            try verifyDisplay(home.id, selected: subject)
            // A pinned workspace cannot leave its assigned display.
            try #require(app.engine.workspace.pinned)
            try await press("alt+shift+tab")
            try verifyDisplay(home.id, selected: subject)
            let free = vertical ? "FreeVertical" : "FreeHorizontal"
            try app.dispatch("move-app-to-workspace --focus-follows-window -- " + free, activate: true)
            await app.writeTask?.value
            try #require(!app.engine.workspace.pinned)
            try await press("alt+shift+tab")
            try verifyDisplay(away.id, selected: subject)
            connected = [display]
            await refreshDisplays()
            try verifyDisplay(display.id, selected: subject)
        }
        await app.shutDown()
        for window in before.seen {
            let actual = try #require(byID[window.id]?.snapshot()?.rect)
            #expect(actual.approximatelyEquals(window.frame.rect))
        }
        #expect(journal.read().isEmpty)
        print("Verified \(trips) two-application trips with native frame, focus and recovery checks.")
    }
}
