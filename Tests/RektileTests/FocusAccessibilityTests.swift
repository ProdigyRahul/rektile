import AppKit
import Testing

@testable import Rektile

extension AccessibilityTests {
    /// A focus event about the window that is already selected must not
    /// reread the desktop, but every other kind of change still does.
    @Test @MainActor func focusEchoesDoNotRescanWindows() async throws {
        try #require(Accessibility.trusted)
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
        let windows = try #require(ax.windows).filter(\.movableWindow)
        try #require(windows.count == 3)
        let info = ApplicationInfo(pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
        let real = try #require(Display.connected().first)
        let desk = Display(
            id: real.id, name: "Test", bounds: real.bounds, usable: real.usable.insetBy(dx: 20, dy: 30))
        let desktop = DesktopSource(
            displays: { [desk] }, applications: { [info] }, frontmost: { pid }, activate: { _ in })
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Controller(store: SettingsStore(directory: folder), support: folder, desktop: desktop)
        defer {
            app.events.stop()
            app.hotkeys.stop()
        }
        let profile = "persistent-workspaces = ['1', '2']\n[mode.main.binding]\nalt-1 = 'workspace 1'\n"
        try app.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(profile.utf8)), save: false)
        app.start()
        for _ in 0..<120 {
            if app.isLive && app.engine.tiles.count == 3 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        // From here on, only explicit requests cause a scan. A full scan
        // observes the application again, so stopping events is not enough.
        app.events.change = nil
        func scan(_ reason: DesktopEvents.Reason, immediately: Bool = false) async {
            app.scheduleScan(reason, immediately: immediately)
            // A placement that learns a size limit schedules another scan.
            while true {
                let pending = (app.refreshTask, app.writeTask)
                await pending.0?.value
                await pending.1?.value
                await Task.yield()
                if app.refreshTask == pending.0 && app.writeTask == pending.1 { break }
            }
        }
        await scan(.structure, immediately: true)
        #expect(!app.request.windows)
        let selected = app.engine.selected
        let tile = try #require(app.engine.selectedTile?.frame.rect)
        let element = try #require(windows.first { $0.snapshot()?.rect.approximatelyEquals(tile) == true })
        try #require(element.raise())
        await scan(.structure, immediately: true)
        try #require(app.engine.selected == selected)

        // A displaced tile shows whether the windows were read again.
        let displaced = tile.offsetBy(dx: 31, dy: 17)
        func displace() throws {
            element.position(displaced.origin)
            try #require(element.snapshot()?.rect.origin == displaced.origin)
        }
        try displace()
        for reason in [DesktopEvents.Reason.focus, .activation(pid)] {
            await scan(reason)
            #expect(!app.request.focus && app.request.activated == nil)
            #expect(element.snapshot()?.rect.origin == displaced.origin)
        }
        // A frame event is not lost when a focus event replaces its scan.
        app.scheduleScan(.frame)
        await scan(.focus)
        #expect(element.snapshot()?.rect.approximatelyEquals(tile) == true)
        for reason in [DesktopEvents.Reason.frame, .structure, .applications, .periodic, .screens] {
            try displace()
            await scan(reason)
            #expect(element.snapshot()?.rect.approximatelyEquals(tile) == true, "\(reason)")
        }
        // Focus on a different window is still followed.
        let other = try #require(windows.first { !CFEqual($0, element) })
        try #require(other.raise())
        await scan(.focus)
        #expect(app.engine.selected != selected)
        let followed = try #require(app.engine.selectedTile?.frame.rect)
        #expect(other.snapshot()?.rect.approximatelyEquals(followed) == true)
        await app.shutDown()
    }
}
