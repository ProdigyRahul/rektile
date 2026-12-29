import AppKit
import Testing

@testable import Rektile

@MainActor
struct WindowSettingsTests {
    private func temporaryStore() throws -> SettingsStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return SettingsStore(directory: folder)
    }

    /// The exact members that 0.4.12 writes, with values other than the defaults.
    @Test func settingsFromAnEarlierVersionLoadUnchanged() throws {
        let desk = #"{"layout":"grid","name":"Code","ratio":60}"#
        let source = """
            {"bindings":[{"command":"float","keys":"off"}],"gap":7,"margin":0,"modifier":"alt",
            "rules":[{"behavior":"float","bundleID":"org.example.Fixture"}],"smart":true,"version":1,
            "workspaces":[\(Array(repeating: desk, count: 9).joined(separator: ","))]}
            """
        let config = try ResolvedSettings.parse(Data(source.utf8)).config
        #expect(config.gap == 7 && config.margin == 0 && config.smart && config.modifier == "alt")
        #expect(config.workspaces == Array(repeating: .init(name: "Code", layout: "grid", ratio: 60), count: 9))
        #expect(config.rules.map(\.behavior) == [.float] && config.bindings.map(\.keys) == ["off"])
        #expect(config.soloWidth == 0 && !config.focusFollowsMouse && config.swipeFingers == 0)
        #expect(
            !config.workspaceIndicator && !config.floatNewWindows && !config.peekWorkspaces
                && !config.restoreDisplays && config.displays.isEmpty)
        #expect(config == (try ResolvedSettings.parse(config.encoded()).config))
    }

    @Test(arguments: [Keymap.rektile, .aerospace, .omarchy])
    func singleWindowWidthIsSavedForEveryKeymap(_ keymap: Keymap) throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let app = try Controller(store: store, support: store.directory)
        try app.selectProfile(keymap)
        app.changePreviewCount(1)
        try app.dispatch("solo-width 720", activate: false)
        app.flush()
        #expect(try store.load().config.soloWidth == 720)
        try app.dispatch("undo", activate: false)
        app.flush()
        #expect(try store.load().config.soloWidth == 0)

        var external = try store.load().config
        external.soloWidth = 900
        try store.save(external)
        try app.reload()
        #expect(app.engine.session.solo == 900)
        #expect(try Controller(store: store, support: store.directory).engine.session.solo == 900)
        #expect(throws: EngineError.invalidCommand) { try app.dispatch("solo-width 479", activate: false) }
    }
}

@MainActor
struct PointerFocusTests {
    @Test func dockLayersAndClearWindowsAreNotInFront() {
        func window(_ pid: Int, alpha: Double = 1, x: Int = 0) -> [String: Any] {
            [
                kCGWindowOwnerPID as String: pid, kCGWindowAlpha as String: alpha,
                kCGWindowBounds as String: ["X": x, "Y": 0, "Width": 400, "Height": 300],
            ]
        }
        let list = [window(9), window(5, alpha: 0), window(6, x: 500), window(7), window(8)]
        let stack = OnScreenWindow.stack(at: CGPoint(x: 100, y: 100), in: list, dock: 9)
        #expect(stack.map(\.pid) == [7, 8])
    }

    @Test func onlyAVisibleTileTakesFocus() throws {
        var stack: [OnScreenWindow] = []
        var lookups = 0
        var desktop = DesktopSource()
        desktop.windows = { _ in
            lookups += 1
            return stack
        }
        let app = try Controller(persistent: false, desktop: desktop)
        let tile = try #require(app.engine.visibleTiles.first { $0.id != app.engine.selected })
        let selected = try #require(app.engine.selectedTile?.frame.rect)
        app.labels[tile.id] = WindowLabel(id: tile.id, name: "Notes", bundleID: "org.example.Notes", pid: 70)
        let frame = tile.frame.rect
        let point = CGPoint(x: frame.midX, y: frame.midY)
        let own = OnScreenWindow(pid: 70, frame: frame.insetBy(dx: 6, dy: 9))
        let dialog = frame.insetBy(dx: 90, dy: 90)

        #expect(app.windowToFocus(at: CGPoint(x: selected.midX, y: selected.midY)) == nil && lookups == 0)
        #expect(app.windowToFocus(at: point) == nil && lookups == 1)
        stack = [own, .init(pid: 80, frame: frame)]
        #expect(app.windowToFocus(at: point) == tile.id)
        stack = [.init(pid: 80, frame: dialog), own]
        #expect(app.windowToFocus(at: point) == nil, "Another app's menu or dialog covers the tile")
        stack = [.init(pid: 70, frame: dialog), own]
        #expect(app.windowToFocus(at: point) == nil, "A dialog of the same app covers the tile")
    }

    @Test func pointerMustMoveAndThenRest() {
        var rest = PointerRest()
        func settles(_ x: CGFloat, focus: UInt64 = 1) -> Bool {
            rest.settles(at: .init(x: x, y: 0), focus: focus)
        }
        #expect([5, 5, 5, 5].map { settles($0) } == [false, false, false, false])
        #expect([6, 7, 8, 8, 8, 8, 8].map { settles($0) } == [false, false, false, false, true, false, false])
        #expect([9, 9].map { settles($0) } == [false, false])
        #expect(!settles(9, focus: 2) && !settles(9, focus: 2), "A key press chose another window")
        #expect(!settles(1) && !settles(1))
        rest.interrupt()
        #expect([1, 1, 1].map { settles($0) } == [false, false, false])
        let busy = rest.interval
        for _ in 0..<40 { _ = settles(1) }
        #expect(rest.interval > busy)
        _ = settles(2)
        #expect(rest.interval == busy)
    }

    @Test func everyTilingKeymapCanFollowThePointer() throws {
        let app = try Controller(persistent: false)
        for keymap in [Keymap.rektile, .aerospace, .omarchy, .rectangle, .spectacle] {
            try app.selectProfile(keymap)
            app.setFocusFollowsMouse(false)
            #expect(!app.focusFollowsMouse)
            app.setFocusFollowsMouse(true)
            #expect(app.focusFollowsMouse == !keymap.manual)
        }
        app.setFocusFollowsMouse(false)
        let source = "focus-follows-mouse.enabled = true\n[mode.main.binding]\nalt-h = \"focus left\""
        try app.useProfile(.init(keymap: .aerospace), imported: .parse(Data(source.utf8)))
        #expect(app.focusFollowsMouse && !app.config.focusFollowsMouse)
    }
}

@MainActor
struct SecureInputTests {
    @Test func noticeOnlyAppearsWhileAnActiveShortcutIsPaused() throws {
        var desktop = DesktopSource(registersGlobalKeys: true)
        var held = false
        desktop.secureInput = { held ? SecureInput(app: "Terminal") : nil }
        let app = try Controller(persistent: false, desktop: desktop)
        func notice(_ mode: Controller.Mode = .live) -> SecureInput? {
            // Only the state is read. No shortcut is registered here.
            app.mode = mode
            app.checkSecureInput()
            app.mode = .preview
            return app.secureInput
        }
        held = true
        #expect(notice() == nil, "Every default shortcut has Control")
        try app.selectProfile(.aerospace)
        #expect(notice(.preview) == nil && notice(.paused) == nil, "No shortcut is registered")
        #expect(notice() == SecureInput(app: "Terminal"))
        held = false
        #expect(notice() == nil)
        try app.selectProfile(.rektile)
        try app.editSettings { $0.modifier = "alt" }
        held = true
        #expect(notice() != nil)
    }
}
