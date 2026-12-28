import AppKit
import Testing

@testable import Rektile

@MainActor
struct OmarchyTests {
    private func fixture() throws -> Controller {
        let app = try Controller(persistent: false)
        try app.selectProfile(.omarchy)
        return app
    }

    private func press(_ chord: String, on app: Controller) throws {
        let item = try #require(app.currentShortcuts.first { $0.keys == chord })
        try app.invoke(item, activate: false)
    }

    @Test func allBindingsAreDistinctAndResolvable() throws {
        let app = try fixture()
        #expect(app.engine.names == ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
        #expect(app.shortcuts.count == 119)
        #expect(app.aero?.warnings.isEmpty == true)
        let chords = app.shortcuts.map { $0.mode + ":" + $0.keys }
        #expect(Set(chords).count == chords.count)
        #expect(app.engine.policy.dwindle)
        #expect(app.engine.groups.count >= 1)
        for item in app.shortcuts {
            #expect(Chord(item.keys, modal: item.mode != "main") != nil)
            for command in item.sequence {
                let verb = command.split(separator: " ").first ?? ""
                #expect(
                    [
                        "mode", "group", "launch", "pin", "pseudo", "scratchpad", "scrolling", "focus",
                        "focus-monitor",
                        "move-app-to-workspace", "move-node-to-workspace", "move-workspace-to-monitor",
                        "workspace", "workspace-back-and-forth",
                        "swap", "layout", "resize", "snap", "fullscreen", "macos-native-fullscreen",
                        "shortcuts", "close", "palette", "show",
                    ].contains(String(verb)))
            }
        }
    }

    @Test func workspaceTransferHistoryAndAppMode() throws {
        let app = try fixture()
        try press("ctrl+alt+shift+cmd+0", on: app)
        #expect(app.workspaceKey == "1")
        #expect(app.engine.visibleTiles.count == 2)
        try press("ctrl+cmd+0", on: app)
        #expect(app.engine.selected == 1)
        try press("ctrl+shift+cmd+2", on: app)
        #expect(app.workspaceKey == "2")
        #expect(app.engine.selected == 1)
        try press("alt+cmd+tab", on: app)
        #expect(app.workspaceKey == "0")
        try press("ctrl+cmd+tab", on: app)
        #expect(app.workspaceKey == "1")
        let selected = app.engine.selected
        try press("ctrl+cmd+b", on: app)
        #expect(app.bindingMode == "application")
        try press("alt+5", on: app)
        #expect(app.workspaceKey == "5")
        #expect(app.engine.selected == selected)
        #expect(app.bindingMode == "main")
    }

    @Test func groupedWindowsScratchAndPin() throws {
        let app = try fixture()
        try press("ctrl+alt+cmd+right", on: app)
        #expect(app.engine.visibleTiles.count == 2)
        let front = app.engine.selected
        try press("ctrl+alt+cmd+tab", on: app)
        #expect(app.engine.selected != front)
        try press("ctrl+alt+cmd+g", on: app)
        #expect(app.engine.visibleTiles.count == 3)
        let scratch = app.engine.selected
        try press("ctrl+alt+cmd+s", on: app)
        #expect(app.engine.visibleTiles.count == 2)
        try press("ctrl+cmd+8", on: app)
        try press("ctrl+cmd+s", on: app)
        #expect(app.engine.visibleTiles.count == 1)
        #expect(app.engine.selected == scratch)
        try press("ctrl+cmd+s", on: app)
        #expect(app.engine.visibleTiles.isEmpty)
        try press("ctrl+cmd+1", on: app)
        let pinned = app.engine.selected
        try press("ctrl+cmd+o", on: app)
        try press("ctrl+cmd+6", on: app)
        #expect(app.engine.selected == pinned)
        #expect(app.engine.selectedTile?.state.layer == 1)
        try press("ctrl+cmd+o", on: app)
        #expect(app.engine.selectedTile?.floating == false)
    }

    @Test func scrollStripAndApplicationShortcutsStayInsidePreview() throws {
        let app = try fixture()
        try press("ctrl+cmd+l", on: app)
        #expect(app.engine.workspace.scrolling)
        #expect(app.engine.visibleTiles.count == 2)
        try press("ctrl+cmd+right", on: app)
        try press("ctrl+cmd+right", on: app)
        #expect(app.engine.selected == 3)
        #expect(app.engine.visibleTiles.map(\.id) == [2, 3])
        try press("ctrl+cmd+equal", on: app)
        #expect(app.engine.visibleTiles.map(\.id) == [3])
        try press("ctrl+cmd+l", on: app)
        #expect(app.engine.visibleTiles.count == 3)
        for item in app.currentShortcuts where item.group == "Applications" {
            try app.invoke(item, activate: true)
            #expect(app.message?.hasPrefix("Preview") == true)
        }
        #expect(throws: EngineError.invalidCommand) { try app.openApplication("unknown") }
        try press("ctrl+cmd+k", on: app)
        #expect(app.settingsTab == .shortcuts && app.section == .settings)
    }
}

extension OmarchyTests {
    @Test func dragTargetIsAReversiblePreviewWithAnExactRevision() throws {
        let app = try fixture()
        let tiles = app.engine.visibleTiles
        try #require(tiles.count == 3)
        let a = tiles[0].frame.rect
        let b = tiles[1].frame.rect
        let start = CGPoint(x: a.midX, y: a.midY)
        let finish = CGPoint(x: b.midX, y: b.midY)
        let drag = try #require(
            PointerDrag(model: app.engine, point: start, resize: false, revision: app.revision))
        #expect(drag.window == tiles[0].id)
        #expect(drag.command(at: finish, revision: app.revision + 1) == nil)
        #expect(drag.target(at: finish, model: app.engine, revision: app.revision) == b)
        #expect(app.engine.visibleTiles[0].frame.rect == a)
        try app.dispatch(try #require(drag.command(at: finish, revision: app.revision)), activate: false)
        #expect(app.engine.selectedTile?.frame.rect == b)
        try app.dispatch("undo", activate: false)
        #expect(app.engine.selectedTile?.frame.rect == a)
        #expect(
            PointerDrag(model: app.engine, point: CGPoint(x: -1000, y: 2), resize: false, revision: 0) == nil)
        #expect(
            PointerDrag(model: app.engine, point: CGPoint(x: CGFloat.nan, y: 0), resize: false, revision: 0)
                == nil)
    }
}

extension OmarchyTests {
    @Test func applicationChoicesUseOnlyImmediateAppsAndSessionInventory() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        func makeApp(_ path: String, bundle: String) throws {
            let contents = folder.appendingPathComponent(path).appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let values = ["CFBundleIdentifier": bundle, "CFBundlePackageType": "APPL"]
            try PropertyListEncoder().encode(values).write(to: contents.appendingPathComponent("Info.plist"))
        }
        try makeApp("Journal.app", bundle: "org.example.Journal")
        try makeApp("Nested/Sub.app", bundle: "org.example.Sub")
        try makeApp("Self.app", bundle: "app.rektile.mac")
        try makeApp("Browser.app", bundle: "com.apple.Safari")
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("Alias.app"),
            withDestinationURL: folder.appendingPathComponent("Nested/Sub.app"))
        let apps = InstalledApplication.discover(in: [folder])
        #expect(apps.map(\.name) == ["Browser", "Journal"])
        let app = try fixture()
        #expect(app.installedApps.isEmpty)
        app.installedApps = apps
        let choices = ActionSearch(app).items.compactMap(\.application)
        #expect(choices.map(\.name) == ["Journal"])
        try app.selectProfile(.aerospace)
        #expect(app.installedApps.isEmpty)
        #expect(ActionSearch(app).items.compactMap(\.application).isEmpty)
    }
}
