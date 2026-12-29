import AppKit
import Testing

@testable import Rektile

@MainActor
struct ProfileTests {
    private func dispatch(_ chord: String, on controller: Controller) throws {
        let binding = try #require(controller.currentShortcuts.first { $0.keys == chord })
        try controller.invoke(binding, activate: false)
    }

    @Test func stockNavigationAndModeChain() throws {
        let manager = try Controller(persistent: false)
        try manager.selectProfile(.aerospace)
        #expect(manager.engine.pages.count == 31)
        #expect(manager.shortcuts.count == 85)
        #expect(manager.currentShortcuts.count == 77)
        #expect(manager.engine.arrangement == .columns)
        try dispatch("alt+shift+a", on: manager)
        #expect(manager.workspaceKey == "1")
        #expect(manager.engine.visibleTiles.count == 2)
        try dispatch("alt+a", on: manager)
        #expect(manager.workspaceKey == "A")
        #expect(manager.engine.selected == 1)
        try dispatch("alt+tab", on: manager)
        #expect(manager.workspaceKey == "1")
        try dispatch("alt+shift+semicolon", on: manager)
        #expect(manager.bindingMode == "service")
        #expect(manager.currentShortcuts.count == 8)
        try dispatch("f", on: manager)
        #expect(manager.bindingMode == "main")
        #expect(manager.engine.selectedTile?.floating == true)
        try dispatch("alt+shift+semicolon", on: manager)
        try dispatch("backspace", on: manager)
        #expect(manager.engine.visibleTiles.count == 1)
        #expect(manager.bindingMode == "main")
        try manager.selectProfile(.rektile)
        #expect(manager.engine.pages.count == 9)
    }

    /// `list-workspaces --empty no | workspace --stdin next`
    @Test func workspaceFromAListContinuesFromAnEmptyOne() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        func go(_ target: String) throws -> String {
            _ = try app.evaluate("list-workspaces --monitor focused --empty no | " + target, activate: false)
            return app.workspaceKey
        }
        try app.dispatch("workspace 7", activate: false)
        #expect(throws: EngineError.unavailable) { try go("workspace --stdin next") }
        #expect(try go("workspace --stdin prev") == "4")
        try app.dispatch("workspace 7", activate: false)
        #expect(try go("workspace --stdin --wrap-around next") == "1")
    }

    @Test func dynamicDestinationsCommitOnlyAfterAValidMove() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        let original = app.engine.names
        let selected = app.engine.selected
        #expect(throws: EngineError.unavailable) {
            try app.engine.execute("move-node-to-workspace --window-id 123456 -- Scratch desk")
        }
        #expect(app.engine.names == original)
        #expect(app.engine.selected == selected)
        try app.engine.execute("move-node-to-workspace --focus-follows-window -- Scratch desk")
        #expect(app.engine.names == original + ["Scratch desk"])
        #expect(app.workspaceKey == "Scratch desk" && app.engine.selected == selected)
        try app.engine.execute("workspace -- next")
        #expect(app.workspaceKey == "next")
        try app.engine.execute("workspace -- Scratch desk")
        #expect(app.engine.names == original + ["Scratch desk", "next"])
        #expect(app.engine.selected == selected)
    }

    @Test func namedProfilesSurviveReloadWithoutReplacingRektileSettings() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        var prefs = try ResolvedSettings.defaults().config
        prefs.workspaces[0].name = "Writing"
        try store.save(prefs)
        let original = try Data(contentsOf: store.url)
        let first = try Controller(store: store, support: directory)
        try first.selectProfile(.aerospace)
        try first.dispatch("workspace C", activate: false)
        first.flush()
        let reloaded = try Controller(store: store, support: directory)
        #expect(reloaded.input.keymap == .aerospace)
        #expect(reloaded.engine.names.contains("C"))
        try reloaded.selectProfile(.rektile)
        #expect(reloaded.windowName == "Writing")
        #expect(try Data(contentsOf: store.url) == original)
    }

    @Test func displayPatternsAreOrderedAndReconnectIsStable() throws {
        let config = """
            persistent-workspaces = ["1","2","3","4","0"]
            [workspace-to-monitor-force-assignment]
            1 = "built-in"
            2 = ["studio", "secondary", 1]
            3 = ["portrait", 2]
            [mode.main.binding]
            alt-h = "focus left"
            """
        let profile = try AeroProfile.parse(Data(config.utf8))
        var engine = Engine()
        engine.configure(profile)
        func screen(_ id: UInt64, _ name: String, _ x: Int, _ builtIn: Bool = false) -> Display {
            let box = CGRect(x: x, y: 0, width: 1440, height: 900)
            return Display(id: id, name: name, bounds: box, usable: box, builtIn: builtIn)
        }
        let main = screen(10, "Laptop", 0, true)
        let left = screen(20, "Studio monitor", -1440)
        let right = screen(30, "Portrait", 1440)
        let displays = [main, left, right]
        #expect(displays.resolve(["secondary"]) == nil)
        #expect(displays.resolve(["1"])?.id == left.id)
        #expect(displays.resolve(["main"])?.id == main.id)
        #expect(displays.resolve(["por.*trait"])?.id == right.id)
        engine.assign(displays, pins: profile.pins)
        try engine.observe([], areas: displays.sortedForTiling.map(\.workArea))
        #expect(engine.screens.map(\.page) == [2, 1, 3])
        try engine.execute("focus-monitor --wrap-around left")
        #expect(engine.currentScreen?.id == left.id)
        try engine.execute("focus-monitor --wrap-around left")
        #expect(engine.currentScreen?.id == right.id)
        engine.assign([main], pins: profile.pins)
        try engine.observe([], areas: [main.workArea])
        #expect(engine.currentScreen?.id == main.id)
        engine.assign(displays, pins: profile.pins)
        try engine.observe([], areas: displays.sortedForTiling.map(\.workArea))
        #expect(engine.screens.map(\.page) == [2, 1, 3])
    }

    @Test func allAppWindowsMoveTogetherAcrossTheBridge() throws {
        let display = PreviewDesktop.display
        let observations = (1...4).map { i in
            ObservedWindow(
                id: UInt64(i), frame: Frame(display.usable), route: 1, app: i < 3 ? 10 : 11,
                floating: false, sleeping: false, min_width: 0, min_height: 0)
        }
        var model = Engine()
        model.configure(try AeroProfile.read(AeroProfile.stockURL()))
        try model.observe(observations, areas: [display.workArea], active: 1)
        try model.execute("move-app-to-workspace --focus-follows-window A")
        #expect(model.key(model.page) == "A")
        #expect(model.visibleTiles.map(\.app) == [10, 10])
        try model.execute("workspace-back-and-forth")
        #expect(model.visibleTiles.map(\.app) == [11, 11])
        try model.execute("join-with right")
        #expect(model.groups.count == 1)
        try model.execute("flatten-workspace-tree")
        #expect(model.groups.isEmpty)
    }

    @Test func stockBindingsReplayWithoutUnsupportedCommands() throws {
        let profile = try AeroProfile.read(AeroProfile.stockURL())
        try replay(profile, choice: .aerospace)
    }

    /// Optional, read-only verification for a local keymap. Never print
    /// the file, app identifiers, patterns or keyboard contents.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["REKTILE_CHECK_PERSONAL"] == "1"))
    func localProfileReplay() throws {
        let profile = try AeroProfile.read(AeroProfile.personalURL())
        #expect(profile.warnings.isEmpty)
        try replay(profile, choice: .personal)
    }

    private func replay(_ profile: AeroProfile, choice: Keymap) throws {
        var executed = 0
        var rerun = 0
        for shortcut in profile.shortcuts {
            let controller = try Controller(persistent: false)
            try controller.useProfile(InputProfile(keymap: choice), imported: profile, save: false)
            try controller.enterMode(shortcut.mode)
            #expect(controller.currentShortcuts.filter { $0.keys == shortcut.keys }.count == 1)
            #expect(Chord(shortcut.keys, modal: shortcut.mode != "main") != nil)
            do {
                try controller.invoke(shortcut, activate: false)
                executed += 1
            } catch EngineError.unavailable {
                // Exercise non-edge cases separately. The original profile
                // still has its forced assignments on the first attempt.
                try controller.useProfile(InputProfile(keymap: choice), imported: profile, save: false)
                let order = [
                    CGPoint.zero, CGPoint(x: 1600, y: 0), CGPoint(x: -1600, y: 0),
                    CGPoint(x: 0, y: -900), CGPoint(x: 0, y: 900),
                ]
                let screens = order.enumerated().map { i, point in
                    let frame = CGRect(origin: point, size: CGSize(width: 1600, height: 900))
                    return Display(id: UInt64(i + 1), name: "Test \(i)", bounds: frame, usable: frame)
                }
                controller.engine.assign(screens, pins: [])
                try controller.engine.observe(
                    controller.preview.windows.seen, areas: screens.sortedForTiling.map(\.workArea), active: 2)
                try controller.engine.execute("workspace 2")
                try controller.engine.execute("workspace 1")
                try controller.engine.execute("raise 2")
                if shortcut.command.contains("height") || shortcut.command.hasSuffix("up")
                    || shortcut.command.hasSuffix("down")
                {
                    try controller.engine.execute("layout v_tiles")
                } else {
                    try controller.engine.execute("layout h_tiles")
                }
                try controller.enterMode(shortcut.mode)
                try controller.invoke(shortcut, activate: false)
                rerun += 1
            }
            if shortcut.then.last == "mode main" { #expect(controller.bindingMode == "main") }
            #expect(controller.engine.visiblePages.contains(controller.engine.page))
        }
        #expect(executed + rerun == profile.shortcuts.count)
        print(
            "Profile replay: \(executed) actions completed, \(rerun) further actions completed with directional neighbors, \(profile.shortcuts.count) total"
        )
    }
}

extension ProfileTests {
    @Test func recordedBindingsUseTheirPhysicalKeysAndFollowFlag() throws {
        let source = """
            persistent-workspaces = ["1","2","3","4","0"]
            [mode.main.binding]
            cmd-0 = "workspace 0"
            cmd-shift-0 = "move-node-to-workspace 0"
            cmd-ctrl-0 = "move-node-to-workspace --focus-follows-window 0"
            alt-tab = "workspace-back-and-forth"
            alt-r = "mode resize"
            alt-shift-semicolon = "mode service"
            [mode.resize.binding]
            h = "resize width -50"
            l = "resize width +50"
            enter = "mode main"
            esc = "mode main"
            [mode.service.binding]
            f = ["layout floating tiling", "mode main"]
            esc = "mode main"
            """
        let profile = try AeroProfile.parse(Data(source.utf8))
        let app = try Controller(persistent: false)
        try app.useProfile(InputProfile(keymap: .personal), imported: profile, save: false)
        func key(_ value: UInt16, _ modifiers: NSEvent.ModifierFlags) throws {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
                    context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                    keyCode: value))
            #expect(app.handleLocalKey(event))
        }
        let selected = app.engine.selected
        try key(29, [.command, .shift])
        #expect(app.workspaceKey == "1")
        try key(29, [.command])
        #expect(app.workspaceKey == "0")
        #expect(app.engine.selected == selected)
        try key(48, [.option])
        #expect(app.workspaceKey == "1")
        let second = app.engine.selected
        try key(29, [.control, .command])
        #expect(app.workspaceKey == "0")
        #expect(app.engine.selected == second)
        let previous = try #require(app.engine.selectedTile?.frame.w)
        try key(15, [.option])
        try key(4, [])
        #expect(app.engine.selectedTile?.frame.w == previous - 50)
        try key(37, [])
        try key(36, [])
        #expect(app.bindingMode == "main")
        try key(41, [.option, .shift])
        try key(3, [])
        #expect(app.engine.selectedTile?.floating == true)
        #expect(app.bindingMode == "main")
    }

    @Test func volumeCommandParsingDoesNotTouchAnAudioDevice() {
        #expect(OutputVolume.Adjustment(["volume", "up"]) == .step(0.0625))
        #expect(OutputVolume.Adjustment(["volume", "set", "60", "--no-gui"]) == .set(0.6))
        #expect(OutputVolume.Adjustment(["volume", "mute-toggle"]) == .mute(nil))
        #expect(OutputVolume.Adjustment(["volume", "set", "101"]) == .invalid)
    }
}

extension ProfileTests {
    @Test func conditionalWindowRulesRouteOnceAndPreserveFocus() throws {
        let source = """
            persistent-workspaces = ["1", "2", "Project board", "0"]
            [mode.main.binding]
            alt-p = 'workspace "Project board"'
            [[on-window-detected]]
            if = 'test %{app-name} ~= "^saF" || test %{app-bundle-id} = com.example.Web'
            check-further-callbacks = true
            run = 'layout floating'
            [[on-window-detected]]
            if = 'test-not %{app-name} = Terminal && test %{workspace} = 1'
            run = 'move-node-to-workspace -- "Project board"'
            [[on-window-detected]]
            if.app-id = 'com.apple.Terminal'
            run = 'move-node-to-workspace 0'
            """
        let profile = try AeroProfile.parse(Data(source.utf8))
        let app = try Controller(persistent: false)
        try app.useProfile(InputProfile(keymap: .personal), imported: profile, save: false)
        app.resetPreview()
        let browser = try #require(app.engine.tiles.first { $0.id == 1 })
        #expect(browser.floating)
        #expect(app.engine.key(browser.page) == "Project board")
        #expect(app.workspaceKey == "1")
        #expect(app.engine.tiles.first { $0.id == 2 }?.page == 4)
        #expect(app.engine.tiles.first { $0.id == 3 }?.page == 3)
        try app.dispatch("workspace \"Project board\"", activate: false)
        #expect(app.workspaceKey == "Project board")
        try app.dispatch("move-node-to-workspace --window-id 1 1", activate: false)
        try app.syncPreview()
        #expect(app.engine.tiles.first { $0.id == 1 }?.page == 1)
        try app.dispatch("run-callback --window-id 1 on-window-detected", activate: false)
        #expect(app.engine.tiles.first { $0.id == 1 }?.page == 3)
        #expect(app.workspaceKey == "1")
    }
}

extension ProfileTests {
    @Test func monitorGapsFollowDisplayIdentityAndUseFirstMatchingPattern() throws {
        let config = """
            persistent-workspaces = ["1", "2", "3"]
            gaps.outer.top = [{ monitor.main = 17 }, { monitor."^Studio" = 23 }, 13]
            gaps.outer.left = [{ monitor."1" = 9 }, 12]
            gaps.inner.horizontal = [{ monitor."Studio" = 20 }, 6]
            [mode.main.binding]
            alt-h = "focus left"
            """
        let profile = try AeroProfile.parse(Data(config.utf8))
        #expect(profile.top == 13)
        let sizes = CGRect(x: 0, y: 0, width: 1400, height: 800)
        let main = Display(id: 3, name: "Studio Main", bounds: sizes, usable: sizes)
        let second = Display(
            id: 8, name: "Studio East", bounds: sizes.offsetBy(dx: -1400, dy: 0),
            usable: sizes.offsetBy(dx: -1400, dy: 0))
        let fallback = Display(
            id: 1, name: "Built in", bounds: sizes.offsetBy(dx: 1400, dy: 0),
            usable: sizes.offsetBy(dx: 1400, dy: 0))
        let screens = [main, second, fallback]
        var model = Engine()
        model.configure(profile)
        model.assign(screens, pins: [])
        let windows = (0..<6).map { i -> ObservedWindow in
            let screen = screens[i / 2]
            return ObservedWindow(
                id: UInt64(i + 1), frame: Frame(screen.usable), route: 0, app: 1,
                floating: false, sleeping: false, min_width: 0, min_height: 0)
        }
        try model.observe(windows, areas: screens.sortedForTiling.map(\.workArea))
        #expect(model.tiles.map { $0.frame.y } == [17, 17, 23, 23, 13, 13])
        #expect(model.tiles[0].frame.x == 12)
        #expect(model.tiles[2].frame.x == -1391)
        for index in [0, 2, 4] {
            let a = model.tiles[index].frame
            let b = model.tiles[index + 1].frame
            #expect(b.x - (a.x + a.w) == (index == 4 ? 6 : 20))
        }
        #expect(throws: SettingsError.self) {
            try AeroProfile.parse(Data(config.replacingOccurrences(of: "}, 13]", with: "}]").utf8))
        }
    }
}

extension ProfileTests {
    @Test func nativeCommandsValidateTheirTargetAndRespectOnOff() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        let before = app.engine.visibleTiles.map(\.id)
        for action in [
            "close --window-id", "close --bogus", "close 2", "close-all-windows-but-current 2",
            "macos-native-minimize --window-id 0", "macos-native-fullscreen forever",
        ] {
            #expect(throws: EngineError.invalidCommand) { try app.dispatch(action, activate: false) }
        }
        #expect(app.engine.visibleTiles.map(\.id) == before)
        try app.dispatch("macos-native-fullscreen on", activate: false)
        #expect(app.engine.workspace.zoomed == 1)
        try app.dispatch("macos-native-fullscreen on", activate: false)
        #expect(app.engine.workspace.zoomed == 1)
        #expect(throws: EngineError.unavailable) {
            try app.dispatch("macos-native-fullscreen on --fail-if-noop", activate: false)
        }
        try app.dispatch("macos-native-fullscreen off", activate: false)
        #expect(app.engine.workspace.zoomed == 0)
        try app.dispatch("macos-native-minimize --window-id 3", activate: false)
        #expect(app.engine.visibleTiles.count == 2)
        #expect(app.engine.tiles.first { $0.id == 3 }?.sleeping == true)
        try app.dispatch("minimize-display", activate: false)
        #expect(app.engine.visibleTiles.isEmpty)
        #expect(app.engine.tiles.filter { $0.page == 2 && !$0.sleeping }.count == 2)
    }
}

extension ProfileTests {
    @Test func sidebarAndDropRespectLiteralWorkspaceNames() throws {
        let data = """
            persistent-workspaces = ["1", "2", "next", "prev", "Work desk", "back", "--flag"]
            [mode.main.binding]
            alt-h = "focus left"
            """
        let app = try Controller(persistent: false)
        try app.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(data.utf8)), save: false)
        for page: UInt64 in [3, 4, 5, 6, 7] {
            app.selectWorkspace(page)
            #expect(app.engine.page == page)
            let name = app.engine.key(page)
            try app.dispatch("place 1 -- " + name, activate: false)
            #expect(app.engine.tiles.first { $0.id == 1 }?.page == page)
        }
    }

    @Test func extraDisplaysDoNotOverflowFixedPreferences() throws {
        var preferences = try ResolvedSettings.defaults().config
        var model = preferences.makeEngine()
        let monitors = (1...11).map { i -> Display in
            let box = CGRect(x: i * 1000, y: 0, width: 1000, height: 800)
            return Display(id: UInt64(i), name: "Display", bounds: box, usable: box)
        }
        model.assign(monitors, pins: [])
        try model.observe([], areas: monitors.map(\.workArea))
        #expect(model.desks.count == 11)
        preferences.capture(model)
        #expect(preferences.workspaces.count == 9)
        #expect(preferences.name(for: 11) == "Workspace 11")
        try model.execute("workspace -- 11")
        #expect(model.page == 11)
    }
}
