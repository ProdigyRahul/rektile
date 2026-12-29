import AppKit
import Testing
import os

@testable import Rektile

/// There are no windows here. Listing the apps takes as long as a test wants,
/// and that is part of every scan while none are known.
@MainActor
struct ScanTests {
    private final class Desk {
        var scans = 0
        var time = Duration.milliseconds(40)
        var visible = true
    }

    private func session(_ desk: Desk, _ body: @MainActor (Controller) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let area = CGRect(x: 0, y: 0, width: 1200, height: 800)
        let app = try Controller(
            store: SettingsStore(directory: folder), support: folder,
            desktop: DesktopSource(
                displays: { [Display(id: 1, name: "Test", bounds: area, usable: area)] },
                applications: {
                    desk.scans += 1
                    try? await Task.sleep(for: desk.time)
                    return []
                }, frontmost: { nil }, activate: { _ in }, sessionIsVisible: { desk.visible }))
        app.access.trusted = { true }
        app.access.everyApp = { nil }
        app.start(prompt: false)
        // Only the test reports events.
        app.events.stop()
        await app.refreshTask?.value
        try await body(app)
        app.pause()
        for _ in 0..<200 where app.busy { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func aStreamOfEventsDoesNotStarveScans() async throws {
        let desk = Desk()
        try await session(desk) { app in
            var finished = 0
            app.onChange = { finished += 1 }
            desk.scans = 0
            for i in 0..<120 {
                app.scheduleScan([.structure, .frame, .focus][i % 3])
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(finished >= 2)
            #expect(desk.scans <= 30, "Events are still combined")
            await app.refreshTask?.value
            await app.refreshTask?.value
            #expect(app.request == ScanRequest() && app.scanDeadline == nil && app.scanTask == nil)
        }
    }

    @Test func anEventDuringAScanCausesOneMore() async throws {
        let desk = Desk()
        try await session(desk) { app in
            desk.scans = 0
            app.scheduleScan(.applications, immediately: true)
            let first = app.refreshTask
            for _ in 0..<100 where app.reading == nil { try await Task.sleep(for: .milliseconds(1)) }
            for _ in 0..<5 { app.scheduleScan(.focus) }
            #expect(app.refreshTask != first && first?.isCancelled == false)
            #expect(app.request == ScanRequest(focus: true))
            await app.refreshTask?.value
            #expect(desk.scans == 2 && app.request == ScanRequest())
        }
    }

    @Test func anOvertakenScanGivesBackWhatItWasAskedFor() async throws {
        let desk = Desk()
        try await session(desk) { app in
            app.scheduleScan(.activation(7), immediately: true)
            for _ in 0..<100 where app.reading == nil { try await Task.sleep(for: .milliseconds(1)) }
            try app.dispatch("layout grid", activate: false)
            await app.scanTask?.value
            #expect(app.request.activated == 7 && app.request.applications && app.request.windows)
            await app.refreshTask?.value

            // A selection made in the meantime is newer than the focus event.
            app.scheduleScan(.activation(7), immediately: true)
            for _ in 0..<100 where app.reading == nil { try await Task.sleep(for: .milliseconds(1)) }
            try app.dispatch("workspace 2", activate: true)
            await app.scanTask?.value
            #expect(!app.request.focus && app.request.activated == nil && app.request.windows)
        }
    }

    @Test func onlyADifferenceCountsAsAChange() throws {
        let app = try Controller(persistent: false)
        var next = app.engine
        next.assign([PreviewDesktop.display], pins: [])
        try next.observe(app.preview.windows.seen, areas: [PreviewDesktop.display.workArea])
        #expect(!next.tiles.isEmpty && !next.changed(since: app.engine))
        try next.observe(Array(app.preview.windows.seen.dropLast()), areas: [PreviewDesktop.display.workArea])
        #expect(next.changed(since: app.engine))
    }

    @Test func aScanWithoutNewsDrawsNothingAgain() async throws {
        try await session(Desk()) { app in
            let redraws = OSAllocatedUnfairLock(initialState: 0)
            for reason in [DesktopEvents.Reason.structure, .screens, .periodic] {
                withObservationTracking {
                    _ = (app.engine, app.displays, app.history, app.labels, app.fullscreen, app.nativeFocus)
                } onChange: {
                    redraws.withLock { $0 += 1 }
                }
                app.scheduleScan(reason)
                await app.refreshTask?.value
                #expect(redraws.withLock { $0 } == 0, "\(reason)")
            }
        }
    }

    @Test func repairsBecomeRareWhileNothingHappens() async throws {
        let desk = Desk()
        desk.time = .zero
        try await session(desk) { app in
            /// The ticks of the repair timer that led to a scan.
            @MainActor func due(_ ticks: Range<Int>) async -> [Int] {
                var due: [Int] = []
                for tick in ticks {
                    let before = desk.scans
                    app.scheduleScan(.periodic)
                    await app.refreshTask?.value
                    if desk.scans > before { due.append(tick) }
                }
                return due
            }
            #expect(await due(1..<18) == [1, 2, 3, 8, 16])
            app.scheduleScan(.focus)
            await app.refreshTask?.value
            #expect(await due(18..<25) == [18, 19, 20, 24])
            desk.visible = false
            #expect(await due(0..<9) == [])
            desk.visible = true
            #expect(await due(0..<1) == [0], "Right after unlocking")
        }
    }
}
