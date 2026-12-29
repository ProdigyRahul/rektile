import AppKit
import Testing

@testable import Rektile

@MainActor
struct OverviewTests {
    @Test func hiddenWorkspacesAreLaidOutWithoutChangingTheDesktop() throws {
        let app = try Controller(persistent: false)
        let sent = app.engine.selected
        try app.dispatch("send 2", activate: false)
        let before = app.engine
        let model = OverviewModel(app)
        let second = try #require(model.desks.first { $0.key == "2" })
        #expect(second.windows.contains { $0.id == sent })
        #expect(second.windows.count == app.engine.tiles.filter { $0.page == 2 }.count)
        // The windows share the display as they would after a switch.
        let covered = second.windows.reduce(0) { $0 + $1.frame.width * $1.frame.height }
        #expect(second.windows.allSatisfy { second.area.contains($0.frame) })
        #expect(covered > second.area.width * second.area.height * 0.9)
        #expect(app.engine.tiles.map(\.frame.rect) == before.tiles.map(\.frame.rect))
        #expect(app.engine.page == before.page && app.engine.visiblePages == before.visiblePages)
        #expect(model.selection == before.page)
        #expect((model.desks + model.spare).count == app.engine.pages.count)
    }

    @Test func droppingAWindowMovesItAndUndoPutsItBack() throws {
        let app = try Controller(persistent: false)
        let model = OverviewModel(app)
        let id = app.engine.selected
        let target = try #require(model.spare.last)
        #expect(model.place([String(id)], on: target))
        #expect(app.engine.tiles.first { $0.id == id }?.page == target.id)
        #expect(model.desks.contains { $0.id == target.id && $0.windows.map(\.id) == [id] })
        #expect(!model.place(["not a window"], on: target) && !model.place([], on: target))
        try app.dispatch("undo", activate: false)
        #expect(app.engine.tiles.first { $0.id == id }?.page == app.engine.page)
    }

    @Test func typingAWorkspaceKeyWaitsWhileALongerOneExists() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        try app.dispatch("workspace 10", activate: false)
        let model = OverviewModel(app)
        #expect(model.type("1") == nil && app.engine.key(model.selection) == "1")
        #expect(model.type("0").map(app.engine.key) == "10")
        #expect(model.type("a").map(app.engine.key) == "A")
        #expect(model.type("?") == nil && app.engine.key(model.selection) == "A")
    }

    @Test func arrowsReachEveryWorkspaceAndStayInside() throws {
        let app = try Controller(persistent: false)
        for page in 2...4 { try app.dispatch("place \(page - 1) \(page)", activate: false) }
        let model = OverviewModel(app)
        for _ in 0..<20 { model.move(dx: -1, dy: 0) }
        var seen = [model.selection]
        for _ in 0..<20 {
            model.move(dx: 1, dy: 0)
            if seen.last != model.selection { seen.append(model.selection) }
        }
        #expect(seen == (model.desks + model.spare).map(\.id))
        model.move(dx: 0, dy: 1)
        #expect(model.selection == seen.last)
        model.move(dx: 0, dy: -1)
        #expect(model.selection == model.desks.last?.id)
        for _ in 0..<9 { model.move(dx: 0, dy: -1) }
        #expect(model.desks.prefix(model.columns).contains { $0.id == model.selection })
        for _ in 0..<9 { model.move(dx: 0, dy: 1) }
        #expect(model.selection == model.spare.first?.id)
    }
}
