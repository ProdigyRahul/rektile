import Foundation
import Testing

@testable import Rektile

@MainActor
struct WindowPlanTests {
    @Test func saveApplyAndUndoACompleteArrangement() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        let frames = app.engine.visibleTiles.map { $0.frame.rect }
        let plan = try app.captureLayout(name: "Work desk")
        try app.savePlan(plan)
        #expect(plan.targets.count == 3)
        #expect(app.savedPlans == [plan])
        #expect(try app.inspectCommand("list-plans") == "Work desk\n")
        try app.dispatch("layout v_tiles", activate: false)
        let other = app.engine.visibleTiles.map { $0.frame.rect }
        #expect(other != frames)
        try app.dispatch("window-plan Work desk", activate: false)
        #expect(app.engine.visibleTiles.map { $0.frame.rect } == frames)
        try app.dispatch("undo", activate: false)
        #expect(app.engine.visibleTiles.map { $0.frame.rect } == other)
        try app.dispatch("redo", activate: false)
        #expect(app.engine.visibleTiles.map { $0.frame.rect } == frames)
        var bad = plan.copy()
        bad.targets[2].display = 4
        #expect(throws: SettingsError.self) { try app.applyPlan(bad, activate: false) }
        #expect(app.engine.visibleTiles.map { $0.frame.rect } == frames)
        bad.targets[2].display = 1
        bad.targets[1].bundle = "com.example.Absent"
        #expect(throws: SettingsError.self) { try app.applyPlan(bad, activate: false) }
        #expect(app.engine.visibleTiles.map { $0.frame.rect } == frames)
        var duplicate = plan.copy()
        duplicate.name = "work DESK"
        #expect(throws: SettingsError.self) { try app.savePlan(duplicate) }
        #expect(app.savedPlans.count == 1)
    }

    @Test func duplicatePlacementAndPersistAnAssignedKey() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SettingsStore(directory: folder)
        let app = try Controller(store: store, support: folder)
        let spec = try #require(PlacementSpec.duplicate("snap last-two-thirds"))
        #expect(PlacementSpec.duplicate("snap next-display") == nil)
        let plan = WindowPlan(name: "Two thirds", targets: [PlanEntry(placement: spec)])
        try app.savePlan(plan)
        let action = try #require(app.snapLayer.items.first { $0.command == plan.command })
        try app.assignSnap(action, keys: "ctrl+alt+cmd+z")
        let reloaded = try Controller(store: store, support: folder)
        let hotkey = try #require(reloaded.currentShortcuts.first { $0.keys == "ctrl+alt+cmd+z" })
        try reloaded.invoke(hotkey, activate: false)
        #expect(reloaded.engine.selectedTile?.frame.rect == CGRect(x: 533, y: 0, width: 1067, height: 900))
        try reloaded.removePlan(plan)
        #expect(!reloaded.currentShortcuts.contains { $0.command == plan.command })
        #expect(reloaded.savedPlans.isEmpty && reloaded.input.overrides.isEmpty)
    }

    @Test func profileReloadPreservesTreeAndUsesSymlinkWithoutOverwritingExternalChanges() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SettingsStore(directory: folder)
        let first = try Controller(store: store, support: folder)
        try first.selectProfile(.aerospace)
        let target = folder.appendingPathComponent("actual-profile.json")
        try FileManager.default.moveItem(at: store.profileURL, to: target)
        try FileManager.default.createSymbolicLink(at: store.profileURL, withDestinationURL: target)
        try first.dispatch("join-with right", activate: false)
        let state = first.engine.groups.map(\.id)
        let editor = try Controller(store: store, support: folder)
        let plan = WindowPlan(name: "Design")
        try editor.savePlan(plan)
        #expect(try store.profileURL.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true)
        let data = try Data(contentsOf: target)
        #expect(throws: SettingsStore.WriteError.self) { try first.selectProfile(.rectangle) }
        #expect(try Data(contentsOf: target) == data)
        #expect(first.input.keymap == .aerospace)
        try first.reload(dryRun: true)
        #expect(first.savedPlans.isEmpty)
        try first.reload()
        #expect(first.engine.groups.map(\.id) == state && !state.isEmpty)
        #expect(first.savedPlans == [plan])
        try first.savePlan(WindowPlan(name: "Editing"))
        #expect(try store.readProfile().profile.plans?.count == 2)
    }

    /// The keymap points to an AeroSpace file that cannot be loaded.
    @Test func savedLayoutsSurviveAKeymapThatDoesNotLoad() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let broken = folder.appendingPathComponent("aerospace/aerospace.toml")
        try FileManager.default.createDirectory(
            at: broken.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("[mode.main.binding".utf8).write(to: broken)
        let previous = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"]
        setenv("XDG_CONFIG_HOME", folder.path, 1)
        defer {
            if let previous { setenv("XDG_CONFIG_HOME", previous, 1) } else { unsetenv("XDG_CONFIG_HOME") }
        }
        let store = SettingsStore(directory: folder)
        let plan = WindowPlan(name: "Design")
        let written = InputProfile(keymap: .personal, snapEdges: true, plans: [plan])
        _ = try store.saveProfile(written, replacing: .init())

        let app = try Controller(store: store, support: folder)
        #expect(app.unreadableSettings && app.savedPlans == [plan])
        try app.selectProfile(.rectangle)
        #expect(!app.unreadableSettings)
        let kept = try store.readProfile().profile
        #expect(kept.plans == [plan] && kept.snapEdges && kept.keymap == .rectangle)
    }

    @Test func savedLayoutsCountDisplaysFromTheLeft() throws {
        let app = try Controller(persistent: false)
        let left = CGRect(x: -1600, y: 0, width: 1600, height: 900)
        app.displays.append(Display(id: 2, name: "Left", bounds: left, usable: left))
        // The native keymap lists the main display first, wherever it stands.
        try app.engine.observe(app.preview.windows.seen, areas: app.displays.map(\.workArea), active: 1)
        let plan = try app.captureLayout(name: "Both")
        #expect(plan.targets.filter { $0.display == 2 }.map(\.bundle).contains("com.apple.Safari"))
        #expect(plan.targets.filter { $0.display == 1 }.map(\.bundle).contains("com.apple.mail"))
        let frames = app.engine.tiles.map { $0.frame.rect }
        try app.applyPlan(plan, activate: false)
        #expect(app.engine.tiles.map { $0.frame.rect } == frames)
    }

    @Test func malformedLayoutCannotSmuggleCommandsOrDisableOtherBindings() throws {
        let app = try Controller(persistent: false)
        for width in ["0", "50% 300", "200; close", "--window-id 4", "-3%", "1000000000000000000000"] {
            var plan = WindowPlan(name: "Invalid")
            plan.targets[0].placement.width = width
            #expect(throws: SettingsError.self) { try app.savePlan(plan) }
            #expect(app.savedPlans.isEmpty)
        }
        #expect(app.engine.visibleTiles.count == 3)
    }
}

extension WindowPlanTests {
    @Test func placementLinksAcceptOnlyBoundedGeometryAndExistingNames() async throws {
        func link(_ text: String) throws -> URL {
            try #require(URL(string: PlacementLink.scheme + "://" + text))
        }
        let good = try link(
            "customWindowManagementCommand?position=center&absoluteWidth=500.0&relativeHeight=0.5&relativeXOffset=-0.1"
        )
        #expect(
            try PlacementLink(good)
                == .custom(PlacementSpec(anchor: .center, width: "500.0", height: "r0.5", x: "r-0.1", y: "0")))
        #expect(try PlacementLink(link("window?action=left-half")) == .action("left-half"))
        #expect(try PlacementLink(link("layout?name=Writing%20time")) == .saved("Writing time"))
        for request in [
            "window?action=close", "window?action=reverse-all", "window?name=Work&absoluteWidth=330",
            "window?absoluteWidth=0", "window?relativeWidth=-0.5", "window?relativeXOffset=-1.2",
            "window?absoluteWidth=10&absoluteWidth=20", "layout?position=top", "window?position=invalid",
            "window?absoluteHeight=123%20--window-id%202", "exec-and-forget?name=Editor",
            "window?command=close", "user@window?action=center", "window?action=quit-server",
        ] {
            #expect(throws: EngineError.self) { try PlacementLink(link(request)) }
        }
        let app = try Controller(persistent: false)
        await #expect(throws: SettingsError.self) { try await app.receivePlacement(good) }
        #expect(app.engine.selectedTile?.floating == false)
    }
}
