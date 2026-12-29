import AppKit
import Testing

@testable import Rektile

@MainActor
struct NewWindowTests {
    private func app(_ pid: pid_t, hidden: Bool = false) -> ApplicationInfo {
        ApplicationInfo(pid: pid, name: "App", bundleID: "app", launched: 1, hidden: hidden)
    }

    /// Elements are only compared here, never asked for anything.
    private let windows = (1...5).map { AXUIElementCreateApplication(9_999_900 + $0) }

    @Test func onlyAWindowOpenedWhileTilingIsNew() {
        var opened = OpenedWindows()
        opened.follow([app(1), app(2, hidden: true), app(3)])
        opened.read([windows[0]], of: 1)
        #expect(!opened.contains(windows[0], of: 1) && opened.contains(windows[1], of: 1))
        // The first list counts, also if the app was hidden or did not answer.
        for _ in 0..<2 { opened.follow([app(1), app(2), app(3)]) }
        opened.read([windows[0], windows[1]], of: 1)
        opened.read([windows[2]], of: 2)
        opened.read([windows[3]], of: 3)
        #expect(opened.contains(windows[1], of: 1))
        #expect(!opened.contains(windows[2], of: 2) && !opened.contains(windows[3], of: 3))

        // An app that was launched later has only new windows.
        opened.follow([app(1), app(4), app(5, hidden: true)])
        opened.read([windows[4]], of: 4)
        opened.read([windows[4]], of: 5)
        #expect(opened.contains(windows[4], of: 4) && !opened.contains(windows[4], of: 5))
    }

    @Test func aPauseAnotherSpaceAndAnIgnoreRuleStartOver() {
        var opened = OpenedWindows()
        opened.follow([app(1)])
        opened.read([windows[0]], of: 1)
        #expect(opened.contains(windows[1], of: 1))
        opened.startOver()
        opened.follow([app(1)])
        opened.read([windows[1]], of: 1)
        #expect(!opened.contains(windows[1], of: 1) && opened.contains(windows[2], of: 1))

        opened.follow([app(1), app(2)])
        opened.ignore(2)
        opened.follow([app(1), app(2)])
        opened.read([windows[3]], of: 2)
        #expect(!opened.contains(windows[3], of: 2) && opened.contains(windows[4], of: 2))
    }

    @Test func theSettingFloatsTheNextWindowOnly() throws {
        let app = try Controller(persistent: false)
        app.changePreviewCount(1)
        #expect(app.engine.tiles.allSatisfy { !$0.floating }, "Off by default")
        app.setFloatNewWindows(true)
        #expect(app.config.floatNewWindows && app.engine.tiles.allSatisfy { !$0.floating })
        app.changePreviewCount(1)
        let new = try #require(app.engine.selectedTile)
        #expect(app.engine.tiles.filter(\.floating).map(\.id) == [new.id])
        #expect(new.frame.w == 840 && new.frame.h == 536, "It keeps its size")
        app.perform("float")
        #expect(app.engine.selectedTile?.id == new.id && app.engine.selectedTile?.floating == false)
        app.setFloatNewWindows(false)
        app.changePreviewCount(1)
        #expect(app.engine.tiles.allSatisfy { !$0.floating })
    }

    @Test func importedRulesDecideBeforeTheSetting() throws {
        let source = """
            persistent-workspaces = ["1", "2"]
            [mode.main.binding]
            alt-1 = 'workspace 1'
            [[on-window-detected]]
            if.app-id = 'com.apple.Safari'
            run = 'layout tiling'
            [[on-window-detected]]
            if.app-id = 'com.apple.Terminal'
            run = 'move-node-to-workspace 2'
            """
        let app = try Controller(persistent: false)
        try app.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(source.utf8)), save: false)
        app.resetPreview()
        var seen = [1, 2, 3].map { (id: UInt64) in
            ObservedWindow(
                id: 90 + id, frame: Frame(x: 100, y: 100, w: 500, h: 400), route: 0, app: UInt32(id),
                floating: false, sleeping: false, opened: true, ruled: false, min_width: 0, min_height: 0)
        }
        let names = ["com.apple.Safari", "com.apple.Terminal", "com.apple.Notes"]
        let labels = Dictionary(
            uniqueKeysWithValues: zip(seen, names).map {
                ($0.id, WindowLabel(id: $0.id, name: $1, bundleID: $1, pid: 0))
            })
        try app.routeNewWindows(
            &seen, in: app.engine, labels: labels, areas: [PreviewDesktop.display.workArea],
            screens: [PreviewDesktop.display])
        // A rule that only names a workspace leaves floating to the setting.
        #expect(seen.map(\.ruled) == [true, false, false] && seen[1].route == 2)
        var engine = app.engine
        engine.policy.float_new = true
        try engine.observe(seen, areas: [PreviewDesktop.display.workArea])
        #expect(engine.tiles.filter { $0.id > 90 }.map(\.floating) == [false, true, true])
    }
}

/// These run with the other real windows, in `make test-ax`.
extension AccessibilityTests {
    @Test @MainActor func aNewWindowFloatsAtItsOwnSize() async throws {
        let session = try await Session()
        let app = session.app
        app.setFloatNewWindows(true)
        await app.writeTask?.value
        #expect(app.engine.tiles.allSatisfy { !$0.floating })
        let before = app.engine.visibleTiles.map(\.frame.rect)
        try session.send("+")
        #expect(try await session.eventually { app.engine.tiles.count == 4 })
        await app.writeTask?.value
        let new = try #require(app.engine.tiles.first { $0.floating })
        #expect(new.frame.w == 430)
        #expect(app.engine.visibleTiles.filter { !$0.floating }.map(\.frame.rect) == before)
        #expect(session.shown().contains { $0.approximatelyEquals(new.frame.rect) })
        try app.dispatch("layout --window-id \(new.id) tiling", activate: false)
        await app.writeTask?.value
        #expect(app.engine.tiles.allSatisfy { !$0.floating })
        // Everything is open already when tiling begins again.
        let again = try await session.relaunch()
        #expect(again.config.floatNewWindows && again.engine.tiles.allSatisfy { !$0.floating })
        await again.shutDown()
        await session.end()
    }
}
