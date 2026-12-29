import AppKit
import Testing

@testable import Rektile

@MainActor
struct WindowTabsTests {
    @Test func aGroupKeepsOneTileAndItsTabsAboveIt() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.rektile)
        while app.engine.visibleTiles.count < 4 { app.changePreviewCount(1) }
        let ids = app.engine.visibleTiles.map(\.id)
        let page = app.engine.page
        #expect(app.engine.tabGroups(on: page).isEmpty)
        try app.dispatch("group with \(ids[1]) --window-id \(ids[0])", activate: false)
        let group = try #require(app.engine.tabGroups(on: page).first)
        #expect(Set(group.windows) == [ids[0], ids[1]] && group.front == ids[0])
        #expect(app.engine.visibleTiles.count == 3)
        #expect(app.engine.tileCount(app.engine.tiles.filter { $0.page == page }) == 3)
        let frame = try #require(app.engine.selectedTile).frame.rect
        #expect(group.bar.maxY == frame.minY && group.bar.width == frame.width && group.bar.height == 28)
        #expect(!app.engine.visibleTiles.contains { $0.frame.rect.intersects(group.bar) })

        try app.dispatch("group focus next", activate: false)
        #expect(app.engine.selected == ids[1])
        #expect(app.engine.tabGroups(on: page).first?.front == ids[1])
        #expect(app.engine.tabGroups(on: page).first?.bar == group.bar)
        // Both tabs can be found among all workspaces.
        let shown = try #require(OverviewModel(app).desks.first { $0.id == page })
        #expect(shown.windows.count == 3)
        #expect(shown.windows.first { $0.id == ids[1] }?.tabs.map(\.id) == group.windows)
        try app.dispatch("zoom", activate: false)
        #expect(app.engine.tabGroups(on: page).isEmpty, "A zoomed window covers its tabs")
        try app.dispatch("zoom", activate: false)

        // Without tabs the window takes the whole tile.
        try app.setShowsTabs(false)
        #expect(app.engine.tabGroups(on: page).first?.bar.height == 0)
        #expect(app.engine.selectedTile?.frame.rect == frame.union(group.bar))
        try app.setShowsTabs(true)
        try app.dispatch("group leave", activate: false)
        #expect(app.engine.visibleTiles.count == 4 && app.engine.tabGroups(on: page).isEmpty)
        try app.dispatch("undo", activate: false)
        #expect(app.engine.tabGroups(on: page).first?.windows == group.windows)
    }

    @Test func windowsOfOneAppAreNumbered() {
        func label(_ id: UInt64, _ name: String) -> WindowLabel {
            WindowLabel(id: id, name: name, bundleID: "", pid: 0)
        }
        let labels = [1: label(1, "Terminal"), 2: label(2, "Notes"), 3: label(3, "Terminal")]
        let group = Engine.TabGroup(id: 9, windows: [1, 2, 3], front: 3, bar: .zero)
        let tabs = TabStrip.Tab.all(
            in: group, labels: labels.reduce(into: [:]) { $0[UInt64($1.key)] = $1.value })
        #expect(tabs.map(\.name) == ["Terminal 1", "Notes", "Terminal 2"])
        #expect(tabs.map(\.front) == [false, false, true])
    }
}
