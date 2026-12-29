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

    @Test func aSnapOffersTheFreeSpaceToTheOtherWindows() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.rectangle)
        while app.engine.visibleTiles.count < 4 { app.changePreviewCount(1) }
        #expect(app.openSpace == nil, "Nothing is snapped yet")
        try app.dispatch("snap left-half", activate: false)
        let snapped = app.engine.selected
        let space = try #require(app.openSpace)
        #expect(space.windows.count == 3 && !space.windows.contains(snapped))
        #expect(space.frame.minX >= (app.engine.selectedTile?.frame.rect.maxX ?? .infinity))

        let panel = try #require(SpaceFillerPanel(controller: app))
        #expect(panel.model.items.map(\.id) == space.windows)
        #expect(panel.model.columns * Int(RecentWindowsModel.cell.width) <= Int(space.frame.width))
        #expect(panel.handle(try key(124)) && panel.model.selection == 1)
        #expect(!panel.handle(try key(0)), "Letters choose nothing")
        #expect(panel.handle(try key(36)))
        #expect(app.engine.selected == space.windows[1])
        #expect(app.engine.selectedTile?.frame.rect == space.frame)
        #expect(app.openSpace == nil && SpaceFillerPanel(controller: app) == nil)

        // Tiles fill the display by themselves.
        try app.selectProfile(.rektile)
        try app.dispatch("snap left-half", activate: false)
        #expect(app.openSpace == nil)
    }

    @Test func aQuickPressBorrowsTheLastWindowAndReturnsIt() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.rektile)
        let own = Set(app.engine.visibleTiles.map(\.id))
        let frames = app.engine.visibleTiles.map(\.frame.rect)
        let last = app.engine.selected
        app.onBorrow = { modifiers in
            RecentWindowsPanel(controller: app, modifiers: modifiers, borrows: true) { [] }.present()
        }
        try app.dispatch("workspace 5", activate: false)
        let model = RecentWindowsModel(app, elsewhere: true)
        #expect(model.items.first?.id == last && own.isSubset(of: model.items.map(\.id)))
        app.pressedShortcut = Shortcut(command: "borrow", title: "", group: "", keys: "ctrl+alt+i")
        try app.dispatch("borrow", activate: false)
        #expect(app.engine.page == 5 && app.engine.visibleTiles.map(\.id) == [last])
        #expect(app.engine.selectedTile?.loan.page == 1)
        #expect(!RecentWindowsModel(app, elsewhere: true).items.contains { $0.id == last })
        try app.dispatch("borrow", activate: false)
        #expect(app.engine.visibleTiles.isEmpty)
        try app.dispatch("workspace 1", activate: false)
        #expect(app.engine.visibleTiles.map(\.frame.rect) == frames)
    }

    private func key(_ code: UInt16) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
    }
}
