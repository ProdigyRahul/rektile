import AppKit
import Testing

@testable import Rektile

@MainActor
struct WorkspaceIndicatorTests {
    private let left = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    private let right = CGRect(x: 1600, y: -200, width: 1200, height: 900)

    private func display(_ id: UInt64, _ area: CGRect) -> Display {
        Display(id: id, name: "Test \(id)", bounds: area, usable: area.insetBy(dx: 0, dy: 20))
    }

    private func pages(_ engine: Engine) -> [UInt64: String] {
        Dictionary(uniqueKeysWithValues: engine.screens.map { ($0.id, engine.key($0.page)) })
    }

    @Test func onlyADisplayWithAnotherWorkspaceCounts() throws {
        let displays = [display(1, left), display(2, right)]
        var engine = Engine()
        engine.assign(displays, pins: [])
        try engine.observe([], areas: displays.map(\.workArea))
        let before = pages(engine)
        func changed() -> UInt64? { WorkspaceIndicator.changed(from: before, to: engine)?.id }
        #expect(before == [1: "1", 2: "2"] && changed() == nil)
        #expect(WorkspaceIndicator.changed(from: [:], to: engine) == nil, "A display was connected")

        try engine.execute("workspace 1")
        #expect(changed() == nil, "Already there")
        try engine.execute("workspace 2")
        #expect(changed() == nil, "It was visible on the other display")
        try engine.execute("workspace 5")
        #expect(changed() == 2)
        try engine.execute("workspace 1")
        #expect(changed() == 2, "The other display still differs")
        try engine.execute("workspace 7")
        #expect(changed() == 1, "Both changed, and this one has the keyboard")
    }

    @Test func appsAreListedOnceAndHiddenWindowsAreLeftOut() throws {
        let app = try Controller(persistent: false)
        #expect(WorkspaceSummary(1, in: app).apps.map(\.name) == ["Safari", "Terminal", "Notes"])
        app.perform("raise 2")
        app.perform("macos-native-minimize")
        #expect(WorkspaceSummary(1, in: app).apps.map(\.id) == [1, 3])
        app.labels[3] = WindowLabel(id: 3, name: "Safari", bundleID: "com.apple.Safari", pid: 0)
        #expect(WorkspaceSummary(1, in: app).apps.map(\.id) == [1])
        try app.editSettings { $0.workspaces[4].name = "Research" }
        #expect(WorkspaceSummary(5, in: app) == WorkspaceSummary(name: "Research"))
    }

    /// The panel is never put on the screen here.
    @Test func onePanelIsReusedAndNeverTakesInput() throws {
        _ = NSApplication.shared
        let indicator = WorkspaceIndicator()
        defer { indicator.stop() }
        let first = indicator.prepare(
            WorkspaceSummary(name: "Workspace 1", apps: PreviewDesktop.labels), on: display(1, left),
            primaryTop: 1000)
        let wide = first.frame
        #expect(CGRect(x: 0, y: 20, width: 1600, height: 960).contains(wide))
        #expect(abs(wide.midX - 800) <= 1 && wide.midY < 300 && wide.height == 52)
        let second = indicator.prepare(
            WorkspaceSummary(name: "Workspace 2"), on: display(2, right), primaryTop: 1000)
        #expect(first === second && second.frame.width < wide.width)
        // The second display starts 200 points above the main one.
        #expect(CGRect(x: 1600, y: 320, width: 1200, height: 860).contains(second.frame))

        #expect(!second.isVisible && second.ignoresMouseEvents && !second.hidesOnDeactivate)
        #expect(!second.canBecomeKey && !second.canBecomeMain)
        #expect(second.styleMask.contains(.nonactivatingPanel) && second.level == WorkspaceIndicator.level)
        #expect(second.collectionBehavior.contains([.canJoinAllSpaces, .ignoresCycle, .transient]))
        let long = indicator.prepare(
            WorkspaceSummary(name: String(repeating: "Long name ", count: 30), apps: PreviewDesktop.labels),
            on: display(2, right), primaryTop: 1000)
        #expect(long.frame.width < 700)
    }

    @Test func theIndicatorDoesNotCoverTheWindowUnderThePointer() {
        func window(_ pid: Int, level: Int) -> [String: Any] {
            [
                kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: level,
                kCGWindowBounds as String: ["X": 0, "Y": 0, "Width": 400, "Height": 300],
            ]
        }
        let own = Int(getpid())
        let level = WorkspaceIndicator.level.rawValue
        let list = [window(own, level: level), window(own, level: 3), window(7, level: level)]
        let stack = OnScreenWindow.stack(at: CGPoint(x: 100, y: 100), in: list, dock: nil)
        #expect(stack.map(\.pid) == [getpid(), 7])
        #expect(ApplicationInfo.running().allSatisfy { $0.pid != getpid() }, "Rektile never manages itself")
    }

    /// There are no applications here, so no window is contacted or moved.
    @Test func itFollowsRealSwitchesAndNothingElse() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let screen = display(1, left)
        let app = try Controller(
            store: SettingsStore(directory: directory), support: directory,
            desktop: DesktopSource(
                displays: { [screen] }, applications: { [] }, frontmost: { nil }, activate: { _ in }))
        app.access.trusted = { true }
        app.access.everyApp = { nil }
        var shown: [String] = []
        app.indicator.present = { summary, display in
            #expect(display.id == 1)
            shown.append(summary.name)
        }
        func settle() async throws {
            for _ in 0..<200 where app.engine.screens.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            try await Task.sleep(for: .milliseconds(200))
            await app.writeTask?.value
        }
        app.start(prompt: false)
        try await settle()
        try app.dispatch("workspace 2", activate: true)
        try await settle()
        #expect(shown.isEmpty, "Off by default")

        app.setIndicator(true)
        #expect(try app.store.load().config.workspaceIndicator)
        try await settle()
        #expect(shown.isEmpty, "Turning it on is not a switch")
        try app.dispatch("workspace 3", activate: true)
        try await settle()
        try app.dispatch("workspace 3", activate: true)
        try app.dispatch("layout grid", activate: true)
        app.scheduleScan(.structure)
        try await settle()
        #expect(shown == ["Workspace 3"])
        try app.dispatch("workspace back", activate: true)
        try await settle()
        #expect(shown == ["Workspace 3", "Workspace 2"])

        app.pause()
        for _ in 0..<200 where app.busy { try await Task.sleep(for: .milliseconds(10)) }
        app.start(prompt: false)
        try await settle()
        #expect(shown.count == 2, "Resuming is not a switch either")
        app.pause()
        for _ in 0..<200 where app.busy { try await Task.sleep(for: .milliseconds(10)) }
    }
}
