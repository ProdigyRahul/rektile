import AppKit
import Testing

@testable import Rektile

@MainActor
struct RecentWindowsTests {
    @Test func theOrderFollowsTheFocusAcrossWorkspaces() throws {
        let app = try Controller(persistent: false)
        let ids = app.engine.tiles.map(\.id)
        for id in [ids[2], ids[4], ids[0]] { try app.dispatch("raise \(id)", activate: false) }
        let model = RecentWindowsModel(app)
        #expect(model.items.prefix(3).map(\.id) == [ids[0], ids[4], ids[2]])
        #expect(model.items.count == ids.count && model.selection == 1)
        // Each one knows its own workspace, and has a place on it.
        for item in model.items {
            #expect(app.engine.tiles.first { $0.id == item.id }?.page == item.desk.id)
            #expect(item.desk.windows.contains { $0.id == item.id })
        }
        try app.dispatch("send 5", activate: false)
        #expect(RecentWindowsModel(app).items.contains { $0.id == ids[0] && $0.desk.key == "5" })
    }

    @Test func theSelectionWrapsAroundAndKeepsToItsColumn() throws {
        let app = try Controller(persistent: false)
        let model = RecentWindowsModel(app)
        let count = model.items.count
        model.move(-2)
        #expect(model.selection == count - 1)
        model.move(1)
        #expect(model.selection == 0)
        model.moveRow(-1)
        #expect(model.selection == 0)
        model.moveRow(1)
        #expect(model.selection == (count > model.columns ? model.columns : 0))
    }

    @Test func modifiersComeFromTheRecordedKeys() {
        #expect(Chord.modifiers(of: "alt+tab") == .option)
        #expect(Chord.modifiers(of: "ctrl+shift+cmd+k") == [.control, .shift, .command])
        #expect(Chord.modifiers(of: "f13").isEmpty && Chord.modifiers(of: "off").isEmpty)
    }
}

extension QuickPanelTests {
    @MainActor private final class Keys { var down: NSEvent.ModifierFlags = .option }

    private func open(_ app: Controller, _ keys: Keys, _ modifiers: NSEvent.ModifierFlags = .option)
        -> RecentWindowsPanel
    {
        _ = NSApplication.shared
        let panel = RecentWindowsPanel(controller: app, modifiers: modifiers) { keys.down }
        panel.alphaValue = 0
        panel.present()
        return panel
    }

    private func press(_ code: UInt16, _ flags: NSEvent.ModifierFlags, in panel: NSPanel) throws {
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: code))
        panel.sendEvent(event)
    }

    @Test func lettingGoChoosesTheRecentWindow() async throws {
        let app = try Controller(persistent: false)
        let keys = Keys()
        let panel = open(app, keys)
        defer { panel.close() }
        let items = panel.model.items
        try await Task.sleep(for: .milliseconds(120))
        #expect(panel.isVisible && app.engine.selected == items[0].id)
        panel.advance()
        try press(48, .option, in: panel)
        try press(48, [.option, .shift], in: panel)
        #expect(panel.model.selection == 2)
        keys.down = .shift
        for _ in 0..<500 where panel.isVisible { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!panel.isVisible && app.engine.selected == items[2].id)
    }

    @Test func aQuickTapGoesBackAndForth() throws {
        let app = try Controller(persistent: false)
        let keys = Keys()
        keys.down = []
        let first = app.engine.selected
        let last = RecentWindowsModel(app).items[1].id
        #expect(!open(app, keys).isVisible && app.engine.selected == last)
        #expect(!open(app, keys).isVisible && app.engine.selected == first)
    }

    @Test func escapeLeavesTheFocusAndAMenuChoiceWaits() async throws {
        let app = try Controller(persistent: false)
        let keys = Keys()
        let first = app.engine.selected
        let held = open(app, keys)
        defer { held.close() }
        try press(53, .option, in: held)
        #expect(!held.isVisible && app.engine.selected == first)

        // Opened from the menu, there are no keys to let go of.
        keys.down = []
        let panel = open(app, keys, [])
        defer { panel.close() }
        try await Task.sleep(for: .milliseconds(120))
        #expect(panel.isVisible)
        try press(36, [], in: panel)
        #expect(!panel.isVisible && app.engine.selected == panel.model.items[1].id)
    }
}
