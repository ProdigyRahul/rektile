import AppKit
import Testing

@testable import Raktile

@MainActor
struct SnappingTests {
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
            try app.selectProfile(.raktile)
            #expect(app.engine.visibleTiles.allSatisfy { !$0.floating })
        }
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
        #expect(app.snapLayer.items.count == 147)
        #expect(
            PlacementGlyph(command: "snap bottom-right").frame == CGRect(x: 60, y: 40, width: 60, height: 40))
        #expect(PlacementGlyph(command: "snap stack-all").frame == nil)
        #expect(app.snapLayer.items.allSatisfy { !$0.title.isEmpty && !$0.group.isEmpty })
    }
}
