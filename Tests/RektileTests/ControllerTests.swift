import Foundation
import Testing

@testable import Rektile

@MainActor
struct ControllerTests {
    @Test func waitingForAccessIsSessionOnlyAndCancelable() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        let isolated = DesktopSource(
            displays: { [] }, applications: { [] }, frontmost: { nil }, activate: { _ in })
        let app = try Controller(store: store, support: directory, desktop: isolated)
        for action in ["enable off", "enable toggle"] {
            app.waitForPermission()
            #expect(app.mode == .waiting && app.isPreview && app.permissionTask != nil)
            let waiting = try Controller(store: store, support: directory, desktop: isolated)
            #expect(waiting.mode == .preview && waiting.permissionTask == nil)
            try app.dispatch(action, activate: false)
            #expect(app.mode == .preview && app.permissionTask == nil && !app.isLive)
        }
        for action in ["enable off --wait", "enable toggle --wait", "enable on --unknown"] {
            #expect(throws: EngineError.invalidCommand) { try app.dispatch(action, activate: false) }
        }
        let preview = try Controller(persistent: false, desktop: isolated)
        #expect(throws: EngineError.unavailable) { try preview.dispatch("enable on --wait", activate: false) }
        #expect(preview.mode == .preview && preview.permissionTask == nil)
    }

    @Test func repeatedGeometryDoesNotMergeUndoStepsOrMutateHistory() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        let initial = app.engine.tiles.map { $0.frame.rect }
        for step in 0..<42 {
            try app.dispatch(step.isMultiple(of: 2) ? "layout v_tiles" : "layout h_tiles", activate: false)
        }
        #expect(app.engine.tiles.map { $0.frame.rect } == initial)
        for step in 0..<40 {
            try app.dispatch("undo", activate: false)
            #expect(app.engine.arrangement == (step.isMultiple(of: 2) ? .rows : .columns))
        }
        #expect(!app.history.canUndo)
        for _ in 0..<40 { try app.dispatch("redo", activate: false) }
        #expect(!app.history.canRedo)
        #expect(app.engine.tiles.map { $0.frame.rect } == initial)
        try app.dispatch("layout floating", activate: false)
        #expect(app.engine.selectedTile?.floating == true)
        try app.dispatch("undo", activate: false)
        #expect(app.engine.selectedTile?.floating == false)
        #expect(app.engine.tiles.map { $0.frame.rect } == initial)
    }

    @Test func previewTracksEditsWithoutRealWindows() throws {
        let app = try Controller(persistent: false)
        #expect(app.mode == .preview)
        #expect(app.engine.visibleTiles.count == 3)
        app.selectWorkspace(7)
        #expect(app.engine.visibleTiles.isEmpty)
        app.changePreviewCount(1)
        #expect(app.engine.visibleTiles.count == 1)
        try app.dispatch("layout grid", activate: false)
        try app.dispatch("undo", activate: false)
        #expect(app.engine.arrangement == .tall)
        try app.dispatch("redo", activate: false)
        #expect(app.engine.arrangement == .grid)
        app.changePreviewCount(-1)
        #expect(app.engine.visibleTiles.isEmpty)
        #expect(!app.history.canUndo)
        #expect(!app.history.canRedo)
    }

    @Test func oneUndoForAnEntireDrag() throws {
        let app = try Controller(persistent: false)
        let initialGap = app.engine.session.gap
        app.beginChange()
        for n in 14...23 { try app.dispatch("gap \(n)", activate: false) }
        app.endChange()
        #expect(app.config.gap == 23)
        try app.dispatch("undo", activate: false)
        #expect(app.config.gap == initialGap)
        #expect(!app.history.canUndo)
        try app.dispatch("margin 17", activate: false)
        #expect(!app.history.canRedo)
    }

    @Test func quickActionsFilterAndWrap() throws {
        let app = try Controller(persistent: false)
        let picker = ActionSearch(app)
        #expect(picker.selected?.title == "Safari")
        picker.query = "terminal"
        #expect(picker.selected?.command == "raise 2")
        picker.query = "layout GRID"
        #expect(picker.selected?.command == "layout grid")
        picker.query = "Join"
        #expect(picker.filtered.count == 8)
        picker.advance(-1)
        #expect(picker.selected?.command == "group join down")
        picker.advance(1)
        #expect(picker.selected?.command == "join left")
        picker.query = "No matches for me"
        picker.advance(-1)
        #expect(picker.selected == nil)
        #expect(Set(picker.items.map(\.id)).count == picker.items.count)
    }

    @Test func nativeKeymapOffersPinAndScratchpad() throws {
        let app = try Controller(persistent: false)
        func offered() -> [String] {
            ActionSearch(app).items.map(\.command).filter { $0 == "pin" || $0.hasPrefix("scratchpad") }
        }
        #expect(offered() == ["pin", "scratchpad move"])
        try app.editSettings { $0.bindings = [.init(command: "scratchpad move", keys: "ctrl+alt+s")] }
        let binding = try #require(app.currentShortcuts.first { $0.keys == "ctrl+alt+s" })
        app.trigger(binding, activate: false)
        #expect(app.engine.visibleTiles.count == 2)
        #expect(offered() == ["pin", "scratchpad move", "scratchpad toggle"])
        try app.dispatch("undo", activate: false)
        #expect(app.engine.visibleTiles.count == 3 && offered() == ["pin", "scratchpad move"])
        app.selectWorkspace(7)
        #expect(offered().isEmpty)
    }

    @Test func brokenGeneralSettingsStillRespectImportedBindings() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        let custom = KeyOverride(command: "snap left-half", keys: "alt+h")
        let profile = InputProfile(
            keymap: .aerospace, rectangle: true,
            snap: SnapPreferences(bindings: ["rectangle": [custom]]))
        _ = try store.saveProfile(profile, replacing: .init())
        let invalid = Data(#"{"smart":"invalid"}"#.utf8)
        try invalid.write(to: store.url)
        let app = try Controller(store: store, support: directory)
        #expect(app.unreadableSettings)
        #expect(app.input.keymap == .aerospace)
        let matches = app.currentShortcuts.filter { $0.keys == "alt+h" }
        #expect(matches.map(\.command) == ["focus left"])
        #expect(try Data(contentsOf: store.url) == invalid)
    }

    @Test func invalidConfigIsPreservedUntilItIsFixed() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        let defaults = try ResolvedSettings.defaults().config
        try store.save(defaults)
        let app = try Controller(store: store, support: directory)
        let invalid = Data(#"{"smart":"yes"}"#.utf8)
        try invalid.write(to: store.url)
        #expect(throws: SettingsError.self) { try app.reload() }
        app.perform("gap 16")
        app.flush()
        #expect(try Data(contentsOf: store.url) == invalid)
        var valid = defaults
        valid.gap = 24
        try store.save(valid)
        try app.reload()
        #expect(!app.unreadableSettings)
        #expect(app.engine.session.gap == 24)
        #expect(app.engine.tiles.count == 8)
    }
}

extension ControllerTests {
    @Test func unsavedSliderChangeDoesNotOverwriteExternalEdits() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SettingsStore(directory: directory)
        let defaults = try ResolvedSettings.defaults().config
        try store.save(defaults)
        let app = try Controller(store: store, support: directory)
        app.perform("gap 22")
        var external = defaults
        external.workspaces[0].name = "Research"
        try store.save(external)
        let expected = try Data(contentsOf: store.url)
        app.flush()
        #expect(try Data(contentsOf: store.url) == expected)
        try app.reload()
        #expect(app.windowName == "Research")
        #expect(app.config.gap == defaults.gap)
    }
}

extension ControllerTests {
    @Test func quickSearchIndexesRepeatedAppsKeysAndAccents() throws {
        let app = try Controller(persistent: false)
        for id in [1, 2, 4] as [UInt64] {
            app.labels[id] = WindowLabel(id: id, name: "Café", bundleID: "org.example.Cafe", pid: 0)
        }
        let search = ActionSearch(app)
        search.query = " cafe  "
        #expect(search.filtered.map(\.title) == ["Café 1", "Café 2", "Café"])
        search.advance(1)
        #expect(search.selected?.command == "raise 2")
        search.query = "cafe  workspace 2"
        #expect(search.selection == 0)
        #expect(search.filtered.map(\.command) == ["raise 2", "raise 4"])
        search.query = "⌃⌥H"
        #expect(search.filtered.contains { $0.command == "focus left" })
        search.query = "   "
        #expect(search.filtered == search.items)
        search.query = "missing query field"
        #expect(search.selected == nil)
        search.advance(-1)
        #expect(search.selection == 0)
    }
}
