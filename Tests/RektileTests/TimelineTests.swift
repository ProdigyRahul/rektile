import AppKit
import Testing

@testable import Rektile

@MainActor struct TimelineTests {
    private func window(_ id: UInt64, app: UInt32 = 9) -> ObservedWindow {
        ObservedWindow(
            id: id, frame: Frame(CGRect(x: 200, y: 150, width: 500, height: 400)), route: 0, app: app,
            floating: false, sleeping: false, min_width: 0, min_height: 0)
    }

    @Test func undoKeepsWorkingWhileWindowsOpenAndClose() throws {
        let app = try Controller(persistent: false)
        app.engine = Engine()
        let area = WorkArea(id: 1, area: Frame(CGRect(x: 0, y: 0, width: 1600, height: 1000)), page: 0)
        try app.engine.observe((1...3).map { window($0) }, areas: [area], active: 1)
        app.history = History()
        try app.dispatch("ratio 70", activate: false)
        let wide = app.engine.tiles[0].frame.rect.width
        try app.dispatch("layout grid", activate: false)
        // The third window closes and a fourth one opens.
        try app.engine.observe([1, 2, 4].map { window($0) }, areas: [area], active: 4)
        try app.dispatch("undo", activate: false)
        #expect(app.engine.arrangement == .tall && Set(app.engine.tiles.map(\.id)) == [1, 2, 4])
        #expect(app.engine.tiles.first { $0.id == 1 }?.frame.rect.width == wide)
        let frames = app.engine.visibleTiles.map(\.frame.rect)
        for (index, frame) in frames.enumerated() {
            #expect(!frames[(index + 1)...].contains { $0.intersects(frame) })
        }
        try app.dispatch("redo", activate: false)
        #expect(app.engine.arrangement == .grid && Set(app.engine.tiles.map(\.id)) == [1, 2, 4])
        // More steps than there are change nothing.
        #expect(throws: (any Error).self) { try app.dispatch("undo 3", activate: false) }
        #expect(app.engine.arrangement == .grid && !app.history.canRedo)
        try app.dispatch("undo 2", activate: false)
        #expect(!app.history.canUndo && app.history.canRedo && app.engine.arrangement == .tall)
        for bad in ["undo 0", "undo -1", "undo x", "undo 1 1"] {
            #expect(throws: (any Error).self) { try app.dispatch(bad, activate: false) }
        }
    }

    @Test func theTimelineNamesEveryChangeAndGoesBackInOneStep() throws {
        let app = try Controller(persistent: false)
        let start = app.engine.visibleTiles.map(\.frame.rect)
        for action in [
            "layout grid", "layout rows", "swap right", "gap 20", "zoom", "layout wide", "layout columns",
        ] {
            try? app.dispatch(action, activate: false)
        }
        try app.dispatch("undo", activate: false)
        let model = TimelineModel(app, width: 1280)
        #expect(model.current == model.moments.count - 2 && model.selection == model.current)
        #expect(model.moments[1].title == "Grid" && model.moments.last?.title == "Columns")
        for (command, title) in [
            ("group with 3 --window-id 2", "Group"), ("group leave --window-id 2", "Leave the group"),
            ("swap 1 2", "Move"), ("grab resize 1 1 9 9 --window-id 1", "Resize"), ("margin 4", "Spacing"),
        ] {
            #expect(app.title(of: .command(command)) == title)
        }
        #expect(model.moments[0].desk.windows.map(\.frame) == start)
        // The strip slides to keep the neighbor of the selection in view.
        #expect(model.shown.contains(model.current + 1) && model.shown.count == 6 && model.command == nil)
        for _ in 0..<20 {
            model.move(-1)
            #expect(model.shown.contains(model.selection) && model.shown.contains(max(0, model.selection - 1)))
        }
        #expect(model.selection == 0 && model.command == "undo \(model.current)")
        try app.dispatch(try #require(model.command), activate: false)
        #expect(app.engine.visibleTiles.map(\.frame.rect) == start && !app.history.canUndo)
        model.move(20)
        #expect(model.command == "redo 1" && model.shown.upperBound == model.moments.count)
    }

    @Test func holdingUndoOpensTheTimelineAndLettingGoChooses() async throws {
        let app = try Controller(persistent: false)
        let start = app.engine.visibleTiles.map(\.frame.rect)
        for action in ["layout grid", "layout rows"] { try app.dispatch(action, activate: false) }
        final class Keys { var down: NSEvent.ModifierFlags = [.control, .option] }
        let keys = Keys()
        let panel = TimelinePanel(controller: app, modifiers: [.control, .option]) { keys.down }
        panel.alphaValue = 0
        panel.present()
        let undo = try #require(app.shortcuts.first { $0.command == "undo" })
        let redo = try #require(app.shortcuts.first { $0.command == "redo" })
        #expect(app.followsTimeline(undo) && app.followsTimeline(undo) && panel.model.selection == 0)
        #expect(app.followsTimeline(redo) && panel.model.selection == 1 && app.followsTimeline(undo))
        // Nothing moves before the keys come up.
        #expect(app.engine.arrangement == .rows)
        keys.down = []
        for _ in 0..<50 where panel.isVisible { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!panel.isVisible && app.engine.visibleTiles.map(\.frame.rect) == start)
        #expect(!app.followsTimeline(undo))
        // Escape leaves everything as it is.
        let second = TimelinePanel(controller: app, modifiers: []) { [] }
        second.alphaValue = 0
        second.present()
        second.model.move(1)
        second.orderOut(nil)
        #expect(app.engine.visibleTiles.map(\.frame.rect) == start && app.history.canRedo)
    }
}

extension AccessibilityTests {
    @Test @MainActor func holdingTheUndoKeyShowsTheTimelineAndATapDoesNot() async throws {
        let session = try await Session()
        let app = session.app
        var shown: [NSEvent.ModifierFlags] = []
        app.onTimeline = { shown.append($0) }
        let undo = Shortcut(command: "undo", title: "Undo", group: "Layout", keys: "ctrl+alt+z")
        let ids = app.engine.visibleTiles.map(\.id)
        let frames = app.engine.visibleTiles.map(\.frame.rect)
        for _ in 0..<2 { try app.dispatch("layout v_tiles", activate: false) }
        try app.dispatch("layout h_accordion", activate: false)
        await app.writeTask?.value
        // A tap goes back one step at once.
        app.receiveShortcut(undo)
        #expect(try await session.eventually { session.arranged() })
        app.releaseShortcut(undo)
        try await Task.sleep(for: .milliseconds(450))
        #expect(shown.isEmpty)
        app.receiveShortcut(undo)
        #expect(try await session.eventually { shown == [[.control, .option]] })
        app.releaseShortcut(undo)
        while app.history.canUndo { try app.dispatch("undo", activate: false) }
        await app.writeTask?.value
        #expect(try await session.eventually { session.arranged() })
        #expect(app.engine.visibleTiles.map(\.id) == ids && app.engine.visibleTiles.map(\.frame.rect) == frames)
        await session.end()
    }
}
