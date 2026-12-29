import AppKit
import Testing

@testable import Rektile

@MainActor
struct SnappingTests {
    @Test func anUnboundCatalogIsAvailableOnDemand() throws {
        let app = try Controller(persistent: false)
        #expect(app.snapLayer.isDeferred)
        #expect(app.snapLayer.items.count == 152)
        #expect(app.snapLayer.items.allSatisfy { $0.keys == "off" })
        try app.selectProfile(.rectangle)
        #expect(!app.snapLayer.isDeferred)
        #expect(app.snapLayer.items.contains { $0.keys != "off" })
        try app.selectProfile(.aerospace)
        #expect(app.snapLayer.isDeferred)
        #expect(app.snapLayer.items.count == 152)
    }

    @Test func manualPresetsKeepWindowsFreeAndRestoreOriginalGeometry() throws {
        let app = try Controller(persistent: false)
        for (preset, count, key) in [(Keymap.rectangle, 22, "ctrl+alt+left"), (.spectacle, 16, "alt+cmd+left")]
        {
            try app.selectProfile(preset)
            #expect(app.currentShortcuts.filter { $0.keys != "off" }.count == count)
            #expect(app.engine.visibleTiles.allSatisfy { $0.floating })
            #expect(app.engine.session.margin == 0)
            let original = try #require(app.engine.selectedTile?.frame.rect)
            let sibling = try #require(app.engine.tiles.first { $0.id == 2 }?.frame.rect)
            let action = try #require(app.currentShortcuts.first { $0.keys == key })
            try app.invoke(action, activate: false)
            #expect(app.engine.selectedTile?.frame.rect == CGRect(x: 0, y: 0, width: 800, height: 900))
            #expect(app.engine.tiles.first { $0.id == 2 }?.frame.rect == sibling)
            try app.dispatch("snap restore", activate: false)
            #expect(app.engine.selectedTile?.frame.rect == original)
            try app.selectProfile(.rektile)
            #expect(app.engine.visibleTiles.allSatisfy { !$0.floating })
        }
    }

    @Test func undoKeepsTheCurrentSnappingOptions() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.rectangle)
        try app.dispatch("snap left-half", activate: false)
        try app.changeSnapping { profile in
            var options = profile.snapping
            options.gap = 20
            profile.snap = options
        }
        try app.dispatch("undo", activate: false)
        #expect(app.engine.session.gap == 20)
        try app.dispatch("redo", activate: false)
        #expect(app.engine.session.gap == 20)
    }

    @Test func supplementalKeysKeepAllPrimaryBindingsAndRejectTyping() throws {
        let app = try Controller(persistent: false)
        let config = """
            [mode.main.binding]
            ctrl-alt-j = "focus-monitor down"
            ctrl-alt-k = "focus-monitor up"
            alt-r = "mode resize"
            [mode.resize.binding]
            esc = "mode main"
            """
        let imported = try AeroProfile.parse(Data(config.utf8))
        try app.useProfile(InputProfile(keymap: .personal), imported: imported, save: false)
        try app.changeSnapping { $0.rectangle = true }
        #expect(app.snapLayer.skipped == ["Bottom left", "Bottom right"])
        let keys = app.currentShortcuts.filter { $0.keys != "off" }
        #expect(keys.count == 23)
        #expect(Set(keys.map(\.keys)).count == keys.count)
        #expect(keys.first { $0.keys == "ctrl+alt+j" }?.command == "focus-monitor down")
        let action = try #require(app.snapLayer.items.first { $0.command == "snap center-half" })
        for key in ["ctrl+alt+j", "ctrl+alt+left", "q", "shift+q", "cmd+cmd+v"] {
            #expect(throws: SettingsError.self) { try app.assignSnap(action, keys: key) }
        }
        try app.assignSnap(action, keys: "cmd+alt+z")
        #expect(app.currentShortcuts.first { $0.keys == "alt+cmd+z" }?.command == action.command)
        try app.enterMode("resize")
        #expect(app.currentShortcuts.count == 1)
        try app.enterMode("main")
        try app.changeSnapping { $0.rectangle = false }
        #expect(app.shortcuts == imported.shortcuts)
    }

    @Test func settingsRoundTripWithoutTouchingPrimaryBindings() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        let app = try Controller(store: store, support: directory)
        try app.selectProfile(.rectangle)
        let action = try #require(app.snapLayer.items.first { $0.command == "snap specified" })
        try app.assignSnap(action, keys: "ctrl+cmd+y")
        try app.changeSnapping { choice in
            var options = choice.snapping
            options.width = 905
            options.height = 507
            options.gap = 12
            options.once = true
            choice.snap = options
            choice.snapEdges = true
        }
        let next = try Controller(store: store, support: directory)
        #expect(next.input == app.input)
        #expect(next.engine.session.gap == 12)
        let key = try #require(next.currentShortcuts.first { $0.keys == "ctrl+cmd+y" })
        try next.invoke(key, activate: false)
        #expect(next.engine.selectedTile?.frame.rect.size == CGSize(width: 905, height: 507))
        try next.dispatch("snap left-half", activate: false)
        let width = next.engine.selectedTile?.frame.w
        try next.dispatch("snap left-half", activate: false)
        #expect(next.engine.selectedTile?.frame.w == width)
        try next.assignSnap(key, keys: nil)
        #expect(next.currentShortcuts.first { $0.command == key.command }?.keys == "off")
        #expect(next.config.bindings.isEmpty)
    }

    @Test func dragPreviewAndDropAgreeAcrossDisplaysWithoutMutatingOriginal() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.rectangle)
        let external = Display(
            id: 16, name: "Secondary", bounds: CGRect(x: -1440, y: -100, width: 1440, height: 900),
            usable: CGRect(x: -1440, y: -76, width: 1440, height: 876))
        let screens = [PreviewDesktop.display, external]
        var model = app.engine
        model.assign(screens, pins: [])
        try model.observe(
            [
                ObservedWindow(
                    id: 1, frame: Frame(x: 50, y: 300, w: 500, h: 420), route: 1, app: 3,
                    floating: false, sleeping: false, min_width: 0, min_height: 0)
            ], areas: screens.map(\.workArea), active: 1)
        let start = try #require(EdgeTarget.at(CGPoint(x: -1350, y: 799), displays: screens, prior: nil))
        let inside = try #require(EdgeTarget.at(CGPoint(x: -600, y: 799), displays: screens, prior: start))
        var after = try inside.plan(model, for: 1, catalog: app.snapLayer.items)
        #expect(after.currentScreen?.id == 16)
        #expect(after.selectedTile?.frame.rect == CGRect(x: -1440, y: -76, width: 960, height: 876))
        #expect(model.currentScreen?.id == 1)
        try after.execute("snap restore")
        #expect(after.currentScreen?.id == 1)
        #expect(after.selectedTile?.frame.rect == model.selectedTile?.frame.rect)
        let rect = external.usable
        #expect(Controller.dragged(from: rect, to: rect.offsetBy(dx: 400, dy: 40)))
        #expect(!Controller.dragged(from: rect, to: rect.insetBy(dx: 40, dy: 4)))
        #expect(EdgeTarget.at(CGPoint(x: -500, y: 140), displays: screens, prior: start) == nil)
    }

    @Test func actionsAreSearchableWithoutEnablingGlobalSnapping() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        #expect(!app.input.includesSnapKeys)
        let search = ActionSearch(app)
        search.query = "top left sixth"
        #expect(search.filtered.contains { $0.command == "snap top-left-sixth" })
        #expect(Set(search.items.map(\.id)).count == search.items.count)
        #expect(app.snapLayer.items.count == 152)
        #expect(
            PlacementGlyph(command: "snap bottom-right").frame == CGRect(x: 60, y: 40, width: 60, height: 40))
        #expect(PlacementGlyph(command: "snap stack-all").frame == nil)
        #expect(app.snapLayer.items.allSatisfy { !$0.title.isEmpty && !$0.group.isEmpty })
    }
}

extension SnappingTests {
    @Test func gridSelectionTracksDragDirectionAndRejectsStaleFocus() async throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.rectangle)
        let selection = try GridSelection(app)
        #expect(selection.dimensions == "800 × 900 pt")
        selection.move(dx: 8, dy: 0, extending: false)
        #expect(selection.start == .init(x: 3, y: 0))
        selection.move(dx: -1, dy: -1, extending: true)
        #expect(selection.width == 2 && selection.height == 3)
        selection.drag(
            from: CGPoint(x: 580, y: 395), to: CGPoint(x: 310, y: 230),
            in: CGSize(width: 600, height: 400))
        #expect(selection.width == 3 && selection.height == 2)
        #expect(selection.start == .init(x: 3, y: 2))
        try await app.applyGrid(selection)
        #expect(app.engine.selectedTile?.frame.rect == CGRect(x: 800, y: 450, width: 800, height: 450))
        let original = app.engine.tiles.map { $0.frame.rect }
        let second = try GridSelection(app)
        try app.dispatch("focus next", activate: false)
        try app.dispatch("focus prev", activate: false)
        #expect(app.engine.selected == second.window)
        #expect(!second.stillTargets(app))
        await #expect(throws: SettingsError.self) { try await app.applyGrid(second) }
        #expect(app.engine.tiles.map { $0.frame.rect } == original)
        second.adjust(columns: -20, rows: -20)
        #expect(second.columns == 1 && second.rows == 1 && second.width == 1 && second.height == 1)
        second.adjust(columns: 40, rows: 40)
        #expect(second.columns == 16 && second.rows == 16)
    }

    @Test func applicationFocusSkipsOtherAppsAndOtherWorkspaces() throws {
        var engine = Engine()
        let windows = (1...5).map { (i: Int) -> ObservedWindow in
            let route: UInt64 = i == 4 ? 2 : 1
            let owner: UInt32 = i == 2 ? 200 : 100
            return ObservedWindow(
                id: UInt64(i), frame: Frame(x: 50, y: 60, w: 570, h: 480),
                route: route, app: owner, floating: false, sleeping: false,
                min_width: 0, min_height: 0)
        }
        try engine.observe(windows, areas: [PreviewDesktop.display.workArea], active: 1)
        for id: UInt64 in [3, 5, 1] {
            try engine.execute("focus app-next")
            #expect(engine.selected == id)
        }
        try engine.execute("focus app-prev")
        #expect(engine.selected == 5)
        try engine.execute("focus --window-id 2")
        #expect(throws: EngineError.unavailable) { try engine.execute("focus app-next") }
        #expect(engine.selected == 2)
    }

    @Test func anAppKeyGoesToTheLastWindowAndThenStepsThroughThem() throws {
        let app = try Controller(persistent: false)
        for keymap in [Keymap.rektile, .aerospace, .rectangle] {
            try app.selectProfile(keymap)
            try app.addAppKey("com.apple.Safari")
            #expect(app.recording == "open-app com.apple.Safari")
            app.record(nil)
            let action = try #require(app.shortcuts.first { $0.application == "com.apple.Safari" })
            #expect(action.title == "Open Safari" && action.group == "Applications")
            // The key stays when the keymap changes.
            #expect(action.keys == (keymap == .rektile ? "off" : "ctrl+alt+shift+b"))
            try app.assignSnap(action, keys: "ctrl+alt+shift+b")
            #expect(app.currentShortcuts.first { $0.keys == "ctrl+alt+shift+b" }?.command == action.command)
        }
        #expect(app.input.apps?.count == 1)
        // It is there with every keymap, and nothing else came with it.
        try app.selectProfile(.rektile)
        #expect(app.shortcuts.filter { $0.group == "Applications" }.count == 1)
        #expect(!app.shortcuts.contains { $0.command == "snap left-half" })

        let own = app.engine.tiles.filter { app.labels[$0.id]?.bundleID == "com.apple.Safari" }.map(\.id)
        let first = try #require(own.first)
        try app.dispatch("workspace 5", activate: false)
        try app.dispatch("open-app com.apple.Safari", activate: false)
        #expect(app.engine.selected == first)
        try app.dispatch("open-app com.apple.Safari", activate: false)
        #expect(own.contains(app.engine.selected))
        // Links cannot open apps, and a missing one is only named here.
        try app.dispatch("open-app com.example.missing", activate: false)
        #expect(app.message?.contains("com.example.missing") == true)
        #expect(throws: (any Error).self) { try app.dispatch("open-app", activate: false) }
        try app.removeAppKey("com.apple.Safari")
        #expect(app.input.apps == nil && !app.shortcuts.contains { $0.application != nil })
    }
}
