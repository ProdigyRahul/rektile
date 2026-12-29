import AppKit
import Testing

@testable import Rektile

private func wide(_ id: UInt64 = 5, dock: Bool = false) -> Display {
    Display(
        id: id, name: "Wide", bounds: CGRect(x: 0, y: 0, width: 5120, height: 1440),
        usable: CGRect(x: 0, y: 25, width: dock ? 5040 : 5120, height: 1415), dockAtRight: dock, uuid: "w")
}

struct DisplayAreaTests {
    @Test func areasActAsDisplaysAndKeepTheNumberOfTheirs() {
        let other = Display(id: 9, name: "Other", bounds: .zero, usable: .zero)
        let areas = [wide(dock: true), other].split(by: [DisplaySplit(name: "Wide", split: [25, 50, 25])])
        #expect(areas.map(\.name) == ["Wide (left)", "Wide (center)", "Wide (right)", "Other"])
        #expect(
            areas.map(\.screenNumber) == [5, 5, 5, 9] && Set(areas.map(\.id)).count == 4 && areas[0].id == 5)
        #expect(Set(areas.map(\.identity)).count == 4 && areas[0].identity == "w")
        #expect(areas.prefix(3).map(\.usable.width) == [1260, 2520, 1260])
        #expect(areas.prefix(3).map(\.bounds.maxX) == [1260, 3780, 5120])
        // A window is hidden at the edge of the real display, never at an
        // inner one, and away from the Dock.
        #expect(areas.prefix(3).map(\.dockAtRight) == [false, false, true])
        let size = CGSize(width: 800, height: 600)
        #expect(Array(areas.prefix(3)).parking(size) == [wide(dock: true)].parking(size))
        #expect([other].split(by: [DisplaySplit(name: "Wide", split: [50, 50])]) == [other])
        #expect(wide().areas([70, 70]) == [wide()])
    }

    @Test func windowsMoveBetweenAreasLikeBetweenDisplays() throws {
        let areas = wide().areas([50, 50])
        var engine = Engine()
        engine.assign(areas, pins: [])
        let seen = (1...4).map {
            ObservedWindow(
                id: $0, frame: Frame(CGRect(x: $0 < 4 ? 100 : 3000, y: 100, width: 600, height: 400)), route: 0,
                app: 9, floating: false, sleeping: false, min_width: 0, min_height: 0)
        }
        try engine.observe(seen, areas: areas.map(\.workArea), active: 1)
        #expect(engine.visiblePages == [1, 2])
        func inside() -> Bool {
            engine.tiles.allSatisfy { tile in
                engine.screens.first { $0.page == tile.page }?.area.rect.contains(tile.frame.rect) == true
            }
        }
        #expect(engine.tiles.filter { $0.page == 1 }.count == 3 && inside())
        try engine.execute("place 2 2")
        #expect(engine.tiles.filter { $0.page == 2 }.count == 2 && inside())
        // Turned off again, both workspaces are still there.
        engine.assign([wide()], pins: [])
        try engine.observe(seen, areas: [wide().workArea])
        #expect(engine.screens.count == 1 && engine.tiles.filter { $0.page == 2 }.count == 2)
    }

    @Test func pinnedWindowsStayVisibleWhenTheirDisplayIsUnplugged() throws {
        let areas = wide().areas([50, 50])
        var engine = Engine()
        engine.assign(areas, pins: [])
        let seen = (1...2).map {
            ObservedWindow(
                id: $0, frame: Frame(CGRect(x: $0 == 1 ? 100 : 3000, y: 100, width: 600, height: 400)),
                route: 0,
                app: 9, floating: false, sleeping: false, min_width: 0, min_height: 0)
        }
        try engine.observe(seen, areas: areas.map(\.workArea), active: 2)
        try engine.execute("pin --window-id 2")
        try engine.execute("raise 1")
        #expect(engine.tiles.first { $0.id == 2 }?.page == 2)
        engine.assign([wide()], pins: [])
        try engine.observe(seen, areas: [wide().workArea], active: 1)
        #expect(engine.tiles.first { $0.id == 2 }?.page == 1)
        #expect(engine.desks.allSatisfy { !$0.unplugged })
    }
}

extension AccessibilityTests {
    @Test @MainActor func aSplitDisplayShowsTwoWorkspaces() async throws {
        try #require(Accessibility.trusted)
        let fixture = Process()
        fixture.executableURL = URL(
            fileURLWithPath: try #require(ProcessInfo.processInfo.environment["REKTILE_FIXTURE"]))
        fixture.standardInput = Pipe()
        try fixture.run()
        defer { if fixture.isRunning { fixture.terminate() } }
        let pid = fixture.processIdentifier
        let application = AXUIElement.application(pid)
        for _ in 0..<100 where application.windows?.count != 4 { try await Task.sleep(for: .milliseconds(25)) }
        var physical = try #require(Display.connected().first)
        physical = Display(
            id: physical.id, name: "Test", bounds: physical.bounds, usable: physical.usable,
            dockAtRight: physical.dockAtRight)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Controller(
            store: SettingsStore(directory: folder), support: folder,
            desktop: DesktopSource(
                displays: { [physical] },
                applications: {
                    [
                        ApplicationInfo(
                            pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
                    ]
                }, frontmost: { pid }, activate: { _ in }))
        let profile = "persistent-workspaces = ['1', '2', '3']\n[mode.main.binding]\nalt-1 = 'workspace 1'\n"
        try app.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(profile.utf8)), save: false)
        app.start()
        for _ in 0..<120 where app.engine.tiles.filter({ !$0.sleeping }).count != 3 {
            try await Task.sleep(for: .milliseconds(20))
        }
        await app.writeTask?.value
        #expect(app.engine.screens.count == 1)

        func settled() async {
            await app.refreshTask?.value
            await app.writeTask?.value
        }
        func shown() -> [CGRect] {
            (application.windows ?? []).filter(\.movableWindow).compactMap { $0.snapshot()?.rect }.filter {
                let part = physical.bounds.intersection($0)
                return !part.isNull && part.width > 8 && part.height > 8
            }
        }
        app.setSplit([50, 50], of: "Test")
        await settled()
        #expect(app.engine.screens.count == 2)
        let ids = app.engine.tiles.map(\.id)
        for (id, name) in zip(ids, ["1", "2", "3"]) {
            _ = try? app.dispatch("move-node-to-workspace --window-id \(id) \(name)", activate: false)
        }
        await settled()
        // One window in each half, and the third one hidden beyond the edge.
        let middle = physical.usable.midX
        #expect(shown().count == 2)
        #expect(shown().contains { $0.maxX <= middle + 1 } && shown().contains { $0.minX >= middle - 1 })

        app.setSplit([], of: "Test")
        await settled()
        #expect(app.engine.screens.count == 1 && shown().count == 1 && app.config.displays.isEmpty)
        await app.shutDown()
        app.events.stop()
        app.hotkeys.stop()
        #expect(shown().count == 3)
    }
}
