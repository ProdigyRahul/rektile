import AppKit
import Testing

@testable import Rektile

/// Accessibility requests time out after 120 ms, but a busy app still
/// applies them once it wakes up. The measured frame must win.
extension AccessibilityTests {
    @MainActor struct Session {
        let fixture = Process()
        let input = Pipe()
        let app: Controller
        let desktop: DesktopSource
        let windows: [AXUIElement]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let bounds: CGRect

        let originals: [CGRect]
        let visibility = Visibility()

        /// What macOS would say about the fixture after Command-H.
        final class Visibility { var hidden = false }

        init(dockAtRight: Bool = false, departed: @escaping (pid_t) -> Bool = { _ in false }) async throws {
            try #require(Accessibility.trusted)
            fixture.executableURL = URL(
                fileURLWithPath: try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"]))
            fixture.arguments = ["--select-first"]
            fixture.standardInput = input
            try fixture.run()
            let pid = fixture.processIdentifier
            let ax = AXUIElement.application(pid)
            for _ in 0..<80 {
                if ax.windows?.count == 4 { break }
                try await Task.sleep(for: .milliseconds(25))
            }
            windows = try #require(ax.windows).filter(\.movableWindow)
            try #require(windows.count == 3)
            originals = windows.compactMap { $0.snapshot()?.rect }
            let info = { [visibility] in
                ApplicationInfo(
                    pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: visibility.hidden)
            }
            let real = try #require(Display.connected().first)
            bounds = real.bounds
            let desk = Display(
                id: real.id, name: "Test", bounds: real.bounds, usable: real.usable.insetBy(dx: 20, dy: 30),
                dockAtRight: dockAtRight)
            desktop = DesktopSource(
                displays: { [desk] }, applications: { [info()] }, frontmost: { pid }, departed: departed,
                activate: { _ in })
            app = try await Self.launch(desktop, folder, expecting: 3)
        }

        private static func launch(_ desktop: DesktopSource, _ folder: URL, expecting count: Int) async throws
            -> Controller
        {
            let app = try Controller(store: SettingsStore(directory: folder), support: folder, desktop: desktop)
            let profile = "persistent-workspaces = ['1', '2']\n[mode.main.binding]\nalt-1 = 'workspace 1'\n"
            try app.useProfile(
                InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(profile.utf8)), save: false)
            app.start()
            for _ in 0..<120 {
                if app.isLive && app.engine.tiles.filter({ !$0.sleeping }).count == count { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            try await Task.sleep(for: .milliseconds(400))
            await app.writeTask?.value
            return app
        }

        /// Quit and open Rektile again. The windows stay open.
        func relaunch() async throws -> Controller {
            await app.shutDown()
            return try await launch(expecting: 3)
        }

        func launch(expecting count: Int) async throws -> Controller {
            try await Self.launch(desktop, folder, expecting: count)
        }

        func hang(_ tenths: Int) async throws {
            try input.fileHandleForWriting.write(contentsOf: Data([UInt8(48 + tenths)]))
            try await Task.sleep(for: .milliseconds(15))
        }

        func send(_ key: Character) throws {
            try input.fileHandleForWriting.write(contentsOf: Data(String(key).utf8))
        }

        func eventually(_ condition: () -> Bool) async throws -> Bool {
            for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(40)) }
            return condition()
        }

        /// Managed windows on screen, including any that opened later.
        func shown() -> [CGRect] {
            let all = AXUIElement.application(fixture.processIdentifier).windows ?? []
            return all.filter { $0.kind != nil }.compactMap { $0.snapshot() }.filter {
                let part = bounds.intersection($0.rect)
                return !$0.minimized && !part.isNull && part.width > 8 && part.height > 8
            }.map(\.rect)
        }

        func arranged() -> Bool {
            let shown = windows.compactMap { $0.snapshot() }.filter {
                let part = bounds.intersection($0.rect)
                return !$0.minimized && !part.isNull && part.width > 8 && part.height > 8
            }
            let tiles = app.engine.visibleTiles
            return shown.count == tiles.count
                && tiles.allSatisfy { tile in
                    shown.contains { $0.rect.approximatelyEquals(tile.frame.rect, tolerance: 2) }
                }
        }

        func end() async {
            await app.shutDown()
            app.events.stop()
            app.hotkeys.stop()
            if fixture.isRunning { fixture.terminate() }
            fixture.waitUntilExit()
            try? FileManager.default.removeItem(at: folder)
        }
    }

    @Test @MainActor func aShortHangIsNotReportedAsARefusal() async throws {
        let session = try await Session()
        let app = session.app
        for (tenths, layout) in [(2, "layout v_tiles"), (3, "layout h_tiles"), (2, "layout v_tiles")] {
            app.message = nil
            try await session.hang(tenths)
            try app.dispatch(layout, activate: false)
            await app.writeTask?.value
            #expect(app.message == nil, "\(tenths) \(layout)")
            #expect(session.arranged(), "\(tenths) \(layout)")
        }
        await session.end()
    }

    @Test @MainActor func aSnapSuggestsWindowsAndTheChosenOneFillsTheRest() async throws {
        let session = try await Session()
        let app = session.app
        try app.selectProfile(.rectangle)
        try app.changeSnapping { $0.suggestsWindows = true }
        var panel: SpaceFillerPanel?
        app.onOpenSpace = {
            panel = SpaceFillerPanel(controller: app)
            panel?.present()
        }
        #expect(try await session.eventually { app.engine.visibleTiles.count == 3 && app.engine.selected != 0 })
        await app.writeTask?.value
        // A script that places windows is not asked.
        _ = app.reply(to: "snap right-half")
        await app.writeTask?.value
        #expect(app.suggesting == nil && panel == nil)
        #expect(app.perform("snap left-half", activate: true))
        #expect(try await session.eventually { panel?.isVisible == true })
        // Neither the raised window nor a scan may take it away again.
        try await Task.sleep(for: .milliseconds(500))
        let space = try #require(app.openSpace)
        let open = try #require(panel)
        #expect(open.isVisible && open.model.items.map(\.id) == space.windows)
        let enter = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        open.sendEvent(enter)
        #expect(!open.isVisible && app.engine.selected == space.windows[0])
        await app.writeTask?.value
        #expect(session.shown().contains { $0.approximatelyEquals(space.frame, tolerance: 2) })
        await session.end()
    }

    @Test @MainActor func aRuleLeavesEveryKeyToTheAppInFront() async throws {
        let session = try await Session()
        let app = session.app
        let pid = session.fixture.processIdentifier
        app.scheduleScan(.activation(pid))
        #expect(!app.shortcutsAreOff)
        try app.editSettings {
            $0.rules = [AppRule(bundleID: "fixture", behavior: .tile, workspace: nil, shortcuts: false)]
        }
        #expect(app.shortcutsAreOff)
        app.scheduleScan(.activation(getpid()))
        #expect(!app.shortcutsAreOff)
        app.scheduleScan(.activation(pid))
        #expect(app.shortcutsAreOff)
        try app.editSettings { $0.rules = [] }
        #expect(!app.shortcutsAreOff)
        await session.end()
    }

    @Test @MainActor func aLateReplyCannotStrandAWindowOnAnotherWorkspace() async throws {
        let session = try await Session()
        let app = session.app
        // With the short delay, the app wakes up while its windows are hidden.
        for (tenths, delay) in [(3, 0), (5, 0), (7, 0), (8, 10), (9, 0)] {
            try app.dispatch("move-node-to-workspace 2", activate: false)
            await app.writeTask?.value
            try await Task.sleep(for: .milliseconds(150))
            try await session.hang(tenths)
            try await Task.sleep(for: .milliseconds(delay))
            try app.dispatch("workspace 2", activate: true)
            await app.writeTask?.value
            try app.dispatch("workspace 1", activate: true)
            await app.writeTask?.value
            // Allow for the hang, but not for the periodic repair scan.
            var settled = false
            for _ in 0..<30 where !settled {
                try await Task.sleep(for: .milliseconds(50))
                settled = app.engine.page == 1 && session.arranged()
            }
            #expect(settled, "\(tenths)")
            // A late request must not leave a window in the Dock either.
            #expect(session.windows.allSatisfy { $0.snapshot()?.minimized == false }, "\(tenths)")
            try app.dispatch("workspace 2", activate: true)
            try app.dispatch("move-node-to-workspace --focus-follows-window 1", activate: true)
            await app.writeTask?.value
            try await Task.sleep(for: .milliseconds(200))
        }
        await session.end()
    }
}
