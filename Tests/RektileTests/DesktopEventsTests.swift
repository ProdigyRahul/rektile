import AppKit
import Testing
import os

@testable import Rektile

/// No app is contacted here. A test answers for the apps, as late as it wants.
@MainActor
struct DesktopEventsTests {
    private final class Apps: Sendable {
        let open = OSAllocatedUnfairLock(initialState: false)
        let asked = OSAllocatedUnfairLock<[pid_t]>(initialState: [])

        func answer(_ pid: pid_t) -> Subscription {
            asked.withLock { $0.append(pid) }
            while !open.withLock({ $0 }) { usleep(1000) }
            var observer: AXObserver?
            AXObserverCreate(getpid(), { _, _, _, _ in }, &observer)
            return Subscription(observer: observer, complete: true)
        }
    }

    private func app(_ pid: pid_t) -> ApplicationInfo {
        ApplicationInfo(pid: pid, name: "App", bundleID: "app.\(pid)", launched: 1, hidden: false)
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition())
    }

    @Test func anAppIsFoundWhileMacOSForgetsItsNumber() throws {
        let app = try #require(NSWorkspace.shared.runningApplications.first { $0.processIdentifier > 0 })
        let found = NSRunningApplication.find(app.processIdentifier, byNumber: { _ in nil })
        #expect(found?.processIdentifier == app.processIdentifier)
        #expect(NSRunningApplication.find(0) == nil)
        let process = try Process.run(URL(filePath: "/usr/bin/true"), arguments: [])
        process.waitUntilExit()
        #expect(NSRunningApplication.find(process.processIdentifier, byNumber: { _ in app }) == nil)
    }

    @Test func aBusyAppDoesNotHoldUpTheMainThread() async throws {
        let apps = Apps()
        let events = DesktopEvents()
        defer { events.stop() }
        var changes = 0
        events.change = { if $0 == .structure { changes += 1 } }
        events.subscribe = { pid, _ in apps.answer(pid) }
        let start = ContinuousClock.now
        for _ in 0..<5 { events.watch([app(1), app(2)]) }
        #expect(.now - start < .seconds(1))
        #expect(events.observed.isEmpty)
        apps.open.withLock { $0 = true }
        try await wait { events.observed == [1, 2] }
        events.watch([app(1), app(2)])
        try await Task.sleep(for: .milliseconds(30))
        #expect(apps.asked.withLock { $0 } == [1, 2], "Each app is asked once")
        #expect(changes == 2 && events.unobserved.isEmpty)
    }

    @Test func anAppThatQuitsWhileItIsAskedLeavesNothingBehind() async throws {
        let apps = Apps()
        let events = DesktopEvents()
        defer { events.stop() }
        events.subscribe = { pid, _ in apps.answer(pid) }
        events.watch([app(1), app(2)])
        try await wait { apps.asked.withLock { $0 } == [1] }
        events.watch([app(2)])
        // The identifier is used again before the first answer arrives.
        events.watch([app(1), app(2)])
        events.watch([app(2)])
        apps.open.withLock { $0 = true }
        try await wait { events.observed == [2] }
        try await wait { apps.asked.withLock { $0 } == [1, 2, 1] }
        try await Task.sleep(for: .milliseconds(30))
        #expect(events.observed == [2] && events.unobserved.isEmpty)
        events.watch([app(1), app(2)])
        try await wait { events.observed == [1, 2] }
    }

    @Test func anAppThatDidNotAnswerIsAskedAgainLater() async throws {
        let asked = OSAllocatedUnfairLock(initialState: 0)
        let events = DesktopEvents()
        defer { events.stop() }
        events.subscribe = { _, _ in
            asked.withLock { $0 += 1 }
            return Subscription(observer: nil, complete: false)
        }
        events.watch([app(1)])
        try await wait { events.unobserved == [1] }
        events.watch([app(1)])
        try await Task.sleep(for: .milliseconds(30))
        #expect(asked.withLock { $0 } == 1 && events.observed.isEmpty)
        events.watch([])
        #expect(events.unobserved.isEmpty)
    }
}
