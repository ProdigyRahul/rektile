import AppKit
import Testing

@testable import Raktile

@Test func convertsCoordinatesRelativeToPrimaryDisplay() {
    let left = CGRect(x: -1920, y: -100, width: 1920, height: 1000)
    let upper = CGRect(x: 0, y: 900, width: 1400, height: 900)
    #expect(Display.accessibilityRect(left, primaryTop: 900).minY == 0)
    #expect(Display.accessibilityRect(left, primaryTop: 900).minX == -1920)
    #expect(Display.accessibilityRect(upper, primaryTop: 900).minY == -900)
}

/// Only the runner starts this process. Discovery is bound to its fresh
/// PID and never enumerates or modifies the user's applications.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["RAKTILE_AX_TEST"] == "1"))
struct AccessibilityTests {
    @Test @MainActor func fixtureWindows() async throws {
        let executable = try #require(ProcessInfo.processInfo.environment["RAKTILE_FIXTURE"])
        try #require(Accessibility.trusted, "Grant Accessibility to the test runner to use make test-ax.")
        let fixture = Process()
        fixture.executableURL = URL(fileURLWithPath: executable)
        try fixture.run()
        defer {
            if fixture.isRunning { fixture.terminate() }
            fixture.waitUntilExit()
        }
        let app = AXUIElement.application(fixture.processIdentifier)
        for _ in 0..<60 {
            if app.windows?.count == 4 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let windows = try #require(app.windows)
        #expect(windows.count == 4)
        let movable = windows.filter(\.movableWindow)
        #expect(movable.count == 3)
        let window = try #require(movable.first)
        let initial = try #require(window.snapshot())
        let target = CGRect(x: 100, y: 120, width: 440, height: 310)
        #expect(window.place(target, from: initial.rect))
        try await Task.sleep(for: .milliseconds(80))
        let moved = try #require(window.snapshot())
        #expect(moved.rect.approximatelyEquals(target))
        #expect(window.place(initial.rect, from: moved.rect))
        try await Task.sleep(for: .milliseconds(80))
        #expect(window.snapshot()?.rect.approximatelyEquals(initial.rect) == true)

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let journal = RecoveryJournal(url: directory.appendingPathComponent("recovery.json"))
        let server = WindowServer(journal: journal)
        let pid = fixture.processIdentifier
        let info = ApplicationInfo(pid: pid, name: "Fixture", bundleID: "fixture", launched: 1, hidden: false)
        let display = try #require(Display.connected().first)
        let usable = display.usable
        let area = CGRect(
            x: usable.minX + 20, y: usable.minY + 30, width: min(1000, usable.width - 40),
            height: min(660, usable.height - 60))
        let layoutDisplay = Display(id: display.id, name: "Test", bounds: display.bounds, usable: area)
        let scanned = await server.scan(apps: [info], frontmost: nil, rules: [])
        try #require(scanned.seen.count == 3)
        let firstID = try #require(scanned.seen.first?.id)
        var model = Engine()
        try model.observe(scanned.seen, areas: [layoutDisplay.workArea], active: firstID)
        let report = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(report.refused.isEmpty)
        try await Task.sleep(for: .milliseconds(80))
        for element in movable {
            let frame = try #require(element.snapshot()?.rect)
            #expect(model.tiles.contains { $0.frame.rect.approximatelyEquals(frame) })
        }
        let repeated = await server.scan(apps: [info], frontmost: nil, rules: [])
        #expect(Set(repeated.labels.keys) == Set(scanned.labels.keys))
        try model.execute("layout columns")
        let constrained = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(constrained.limitsChanged)
        let measured = await server.scan(apps: [info], frontmost: nil, rules: [])
        #expect(measured.seen.contains { $0.min_width == 400 })
        try model.observe(measured.seen, areas: [layoutDisplay.workArea])
        let fitted = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(!fitted.limitsChanged)
        #expect(model.effective == .columns)
        for element in movable {
            let frame = try #require(element.snapshot()?.rect)
            #expect(model.tiles.contains { $0.frame.rect.approximatelyEquals(frame) })
        }
        try model.execute("layout tall")
        var samples: [UInt64] = []
        for i in 0..<17 {
            let start = DispatchTime.now().uptimeNanoseconds
            try model.execute("ratio \(i.isMultiple(of: 2) ? 43 : 54)")
            let placed = await server.apply(model, displays: [layoutDisplay], focus: false)
            samples.append(DispatchTime.now().uptimeNanoseconds - start)
            #expect(placed.refused.isEmpty)
        }
        print("Median time to change a split across 3 AppKit windows: \(samples.sorted()[8] / 1000) µs")
        try model.execute("send 2")
        let sent = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(sent.refused.isEmpty)
        #expect(!sent.recoveryError)
        #expect(journal.read().count == 1)
        try model.execute("workspace 2")
        let switched = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(switched.refused.isEmpty)
        #expect(journal.read().count == 2)
        try await Task.sleep(for: .milliseconds(100))
        let visible = movable.filter { win in
            guard let s = win.snapshot() else { return false }
            return !s.minimized && s.rect.intersects(area)
        }
        #expect(visible.count == 1)
        let selected = try #require(model.selectedTile)
        #expect(visible.first?.snapshot()?.rect.approximatelyEquals(selected.frame.rect) == true)
        try model.execute("workspace back")
        _ = await server.apply(model, displays: [layoutDisplay], focus: false)
        #expect(journal.read().count == 1)

        // Simulate losing the first connection before a shutdown.
        let reopened = WindowServer(journal: journal)
        let afterCrash = await reopened.scan(apps: [info], frontmost: nil, rules: [])
        #expect(afterCrash.seen.count == 3)
        #expect(journal.read().isEmpty)
        #expect(afterCrash.seen.allSatisfy { $0.frame.rect.intersects(display.bounds) })
        let refused = await server.restore()
        #expect(refused.isEmpty)
        try await Task.sleep(for: .milliseconds(80))
        for element in movable {
            let frame = try #require(element.snapshot()?.rect)
            #expect(scanned.seen.contains { $0.frame.rect.approximatelyEquals(frame) })
        }
    }
}
