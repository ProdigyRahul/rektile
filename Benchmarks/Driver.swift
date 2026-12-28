import AppKit
import Foundation

/// The entire benchmark has one user-facing window, owned by this process.
/// The fixture never lists, selects or repositions an external window.
@MainActor
private final class Driver: NSObject, NSApplicationDelegate, NSWindowDelegate {
    struct Target {
        let name: String
        let scheme: String
        let url: URL
        let pid: pid_t
    }

    enum Failure: String, Error {
        case badSetup, appUnavailable, hostFailed, hostNotTrusted, focusLost, machineBusy, noScreen
    }

    private var window: NSWindow!
    private let host = Process()
    private var report = Report()
    private var scratch: URL!
    private var output: URL!
    private var area = CGRect.zero
    private var began: UInt64 = 0
    private var wanted: CGRect?
    private var original = CGRect.zero
    private var first: UInt64?
    private var correct: UInt64?
    private var last: UInt64?
    private var changed = 0
    private var previous = CGRect.zero
    private var focusLost = false
    private var armed = false

    private var clock: UInt64 { DispatchTime.now().uptimeNanoseconds }
    private var hasFocus: Bool {
        NSApp.isActive && window.isVisible && window.isKeyWindow && !window.isMiniaturized
            && NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            do {
                try await run()
                report.finished = true
                try save()
                finish(0)
            } catch {
                let reason = (error as? Failure)?.rawValue ?? "harnessError"
                report.notes.append(reason)
                print("Stopped safely (\(reason))")
                try? save()
                finish(1)
            }
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        if armed { focusLost = true }
    }

    func windowDidMove(_ notification: Notification) { recordFrame() }
    func windowDidResize(_ notification: Notification) { recordFrame() }

    private func recordFrame() {
        guard let wanted, let window else { return }
        let frame = window.frame
        if frame != previous {
            previous = frame
            let elapsed = clock - began
            changed += 1
            if first == nil && frame != original { first = elapsed }
            last = elapsed
            if correct == nil && frame.error(from: wanted) <= 1 { correct = elapsed }
        }
    }

    private func save() throws {
        guard let output else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try (encoder.encode(report) + Data([10])).write(to: output, options: .atomic)
    }

    private func finish(_ code: Int32) -> Never {
        armed = false
        if host.isRunning {
            host.terminate()
            host.waitUntilExit()
        }
        window?.orderOut(nil)
        exit(code)
    }

    private func verifyFocus() throws {
        guard !focusLost, hasFocus else { throw Failure.focusLost }
    }

    private func bringUpFixture() async throws {
        guard let display = NSScreen.screens.first else { throw Failure.noScreen }
        area = display.visibleFrame.integral
        guard area.width >= 900 && area.height >= 600 else { throw Failure.noScreen }
        report.display = [area.width, area.height]
        report.scale = display.backingScaleFactor
        original = CGRect(x: area.minX + 41, y: area.maxY - 369, width: 461, height: 311)
        window = NSWindow(
            contentRect: original, styleMask: [.titled, .resizable, .closable, .miniaturizable],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.delegate = self
        window.minSize = .init(width: 100, height: 80)
        window.setFrame(original, display: true)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        let limit = clock + 3_000_000_000
        while !hasFocus && clock < limit { try await Task.sleep(for: .milliseconds(40)) }
        try verifyFocus()
    }

    private func startHost(_ url: URL) async throws -> Target {
        host.executableURL = url.appendingPathComponent("Contents/MacOS/Raktile")
        host.environment = ProcessInfo.processInfo.environment.merging(["RAKTILE_BENCH_ROOT": scratch.path]) {
            _, value in value
        }
        host.standardOutput = FileHandle.nullDevice
        let ready = scratch.appendingPathComponent("ready")
        let start = clock
        try host.run()
        while clock - start < 15_000_000_000 && host.isRunning
            && !FileManager.default.fileExists(atPath: ready.path)
        {
            try await Task.sleep(for: .milliseconds(10))
        }
        if !host.isRunning { print("Host exit \(host.terminationStatus)") }
        if !host.isRunning && host.terminationStatus == 77 { throw Failure.hostNotTrusted }
        guard host.isRunning && FileManager.default.fileExists(atPath: ready.path) else {
            throw Failure.hostFailed
        }
        report.launchToReadyNs = clock - start
        return Target(name: "Raktile", scheme: "raktile-benchmark", url: url, pid: host.processIdentifier)
    }

    private func quietMachine() async throws {
        for _ in 0..<10 {
            let before = machine_load()
            try await Task.sleep(for: .seconds(2))
            let after = machine_load()
            let idle = 1 - busyFraction(before, after)
            let thermal = ProcessInfo.processInfo.thermalState
            report.hostIdleFraction = idle
            report.pressure = after.pressure
            report.thermal = thermal.rawValue
            if (0.75...1).contains(idle), after.pressure == 1, thermal == .nominal || thermal == .fair {
                return
            }
        }
        throw Failure.machineBusy
    }

    private func idle(_ apps: [Target], phase: String, seconds: Int) async throws {
        var current = apps.map { Readings($0.pid) }
        var previous = machine_load()
        for i in 0..<(seconds * 2) {
            try await Task.sleep(for: .milliseconds(500))
            try verifyFocus()
            let fresh = machine_load()
            let busy = busyFraction(previous, fresh)
            for (pos, app) in apps.enumerated() {
                let value = Readings(app.pid)
                report.idle.append(
                    Idle(
                        app: app.name, phase: phase, sample: i, usage: value.since(current[pos]),
                        hostBusy: busy, pressure: fresh.pressure))
                current[pos] = value
            }
            previous = fresh
        }
    }

    private func measure(_ scenario: Scenario, app: Target, round: Int) async throws -> String {
        try verifyFocus()
        guard let running = NSRunningApplication(processIdentifier: app.pid), !running.isTerminated,
            running.bundleURL?.standardizedFileURL.path == app.url.standardizedFileURL.path
        else {
            throw Failure.appUnavailable
        }
        window.setFrame(original, display: true)
        try await Task.sleep(for: .milliseconds(185))
        guard window.frame.error(from: original) <= 1 else { throw Failure.badSetup }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.addsToRecentItems = false
        config.promptsUserIfNeeded = false
        guard let link = URL(string: app.scheme + "://customWindowManagementCommand?" + scenario.query)
        else { throw Failure.badSetup }
        first = nil
        correct = nil
        last = nil
        changed = 0
        wanted = scenario.target
        previous = window.frame
        let load = machine_load()
        let counters = Readings(app.pid)
        try verifyFocus()
        began = clock
        var rejected = false
        do {
            _ = try await NSWorkspace.shared.open([link], withApplicationAt: app.url, configuration: config)
        } catch { rejected = true }
        let limit: UInt64 = 1_500_000_000
        while !rejected && !focusLost && clock - began < limit {
            recordFrame()
            if correct != nil && clock - began >= 160_000_000 { break }
            if let last, correct == nil, clock - began > last + 500_000_000 { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        recordFrame()
        let actual = window.frame
        let delta = actual.error(from: scenario.target)
        let interval = Readings(app.pid).since(counters)
        let activity = busyFraction(load, machine_load())
        wanted = nil
        let status: String
        if focusLost || !hasFocus {
            status = "focus-lost"
        } else if rejected {
            status = "link-rejected"
        } else if first == nil {
            status = "no-move"
        } else if delta > 1 || correct == nil {
            status = "wrong-frame"
        } else {
            status = "ok"
        }
        report.trials.append(
            Trial(
                app: app.name, name: scenario.name, round: round, status: status,
                firstChangeNs: first, matchedNs: correct, lastChangeNs: last, frameEvents: changed,
                expected: scenario.target.samples, actual: actual.samples, maxPointError: delta,
                usage: interval,
                hostBusy: activity))
        try verifyFocus()
        return status
    }

    private func run() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["RAKTILE_BENCH_ROOT"], folder.hasPrefix("/tmp/raktile-bench."),
            let path = env["RAKTILE_BENCH_OUTPUT"], let binary = env["RAKTILE_BENCH_HOST"],
            Bundle.main.bundleIdentifier == "app.raktile.benchmark.fixture"
        else { throw Failure.badSetup }
        scratch = URL(fileURLWithPath: folder)
        output = URL(fileURLWithPath: path)
        let rounds = min(40, max(1, Int(env["RAKTILE_ROUNDS"] ?? "") ?? 20))
        let seconds = min(60, max(1, Int(env["RAKTILE_IDLE"] ?? "") ?? 20))
        let compare = env["RAKTILE_COMPARE"] == "1"
        let raycast = NSRunningApplication.runningApplications(withBundleIdentifier: "com.raycast.macos").first
        {
            $0.bundleURL?.path == "/Applications/Raycast.app" && !$0.isTerminated
        }
        try await bringUpFixture()
        let candidate = try await startHost(URL(fileURLWithPath: binary))
        var apps = [candidate]
        if compare, let raycast, let url = raycast.bundleURL {
            apps.append(Target(name: "Raycast", scheme: "raycast", url: url, pid: raycast.processIdentifier))
        } else if compare {
            report.notes.append("No running Raycast in /Applications. Skipped.")
        }
        for app in apps {
            report.versions[app.name] =
                Bundle(url: app.url)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        }
        armed = true
        try verifyFocus()
        try await quietMachine()
        let cases = Scenario.cases(in: area)
        var active: [Target] = []
        for app in apps {
            let status = try await measure(cases[0], app: app, round: -1)
            print("Warm-up \(app.name) — \(status)")
            if status == "ok" || status == "wrong-frame" {
                active.append(app)
            } else {
                report.notes.append("\(app.name) URL warm-up was \(status). Further requests suppressed.")
            }
        }
        try save()
        guard active.contains(where: { $0.name == "Raktile" }) else { throw Failure.hostFailed }
        try await idle(apps, phase: "before", seconds: seconds)
        try save()
        for round in 0..<rounds {
            for index in cases.indices {
                let scenario = cases[(index + round * 5) % cases.count]
                let order = index.isMultiple(of: 2) ? active : Array(active.reversed())
                for target in order {
                    let status = try await measure(scenario, app: target, round: round)
                    if status == "link-rejected" || status == "no-move" {
                        active.removeAll { $0.name == target.name }
                        report.notes.append("\(target.name) stopped responding. Suppressed further requests.")
                    }
                }
            }
            print("Round \(round + 1) of \(rounds) · \(report.trials.count) observations")
            try save()
            if active.isEmpty { break }
        }
        try await idle(apps, phase: "after", seconds: seconds)
    }
}

@main
private enum Benchmark {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let driver = Driver()
        app.delegate = driver
        withExtendedLifetime(driver) { app.run() }
    }
}
