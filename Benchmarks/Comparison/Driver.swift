import AppKit

@main @MainActor
final class Driver: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static func main() {
        let app = NSApplication.shared
        let driver = Driver()
        app.setActivationPolicy(.accessory)
        app.delegate = driver
        withExtendedLifetime(driver) { app.run() }
    }
    let child = Process()
    let commands = Pipe()
    let ack = Pipe()
    let env = ProcessInfo.processInfo.environment
    var windows: [NSWindow] = []
    var area = CGRect.zero
    var bounds = CGRect.zero
    var mode = ""
    var rounds = 0
    var observing = false
    var lost = false
    var expected: [CGRect] = []
    var targetIndex: Int?
    var wantedFocus = true
    var began: UInt64 = 0
    var first: UInt64?
    var matched: UInt64?
    var last: UInt64 = 0
    var changes = 0
    var events: [[String: Any]] = []
    var now: UInt64 { DispatchTime.now().uptimeNanoseconds }
    var focused: Bool {
        NSApp.isActive && NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid()
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        Task { @MainActor in
            do {
                try await run()
                stop(0)
            } catch {
                print("Fixture failed", error)
                stop(1)
            }
        }
    }
    func applicationDidResignActive(_ notification: Notification) {
        if child.isRunning { lost = true }
    }
    enum Failure: Error { case setup, focus, startup, host, unexpectedFrame, load }
    func stop(_ code: Int32) -> Never {
        observing = false
        if child.isRunning { child.terminate() }
        if child.processIdentifier > 0 { child.waitUntilExit() }
        for w in windows { w.orderOut(nil) }
        exit(code)
    }
    func check() throws {
        guard child.isRunning else {
            print("Host exited", child.terminationStatus)
            throw Failure.host
        }
        guard !lost && focused else { throw Failure.focus }
    }
    func windowDidMove(_ notification: Notification) { record() }
    func windowDidResize(_ notification: Notification) { record() }
    func record() {
        guard observing else { return }
        let elapsed = now - began
        changes += 1
        if first == nil { first = elapsed }
        last = elapsed
        if matched == nil && discrepancy() <= 1 { matched = elapsed }
    }
    func rect(_ x: Int, _ y: Int, _ cols: Int, _ rows: Int) -> CGRect {
        let w = area.width / CGFloat(cols)
        let h = area.height / CGFloat(rows)
        return CGRect(x: area.minX + CGFloat(x) * w, y: area.maxY - CGFloat(y + 1) * h, width: w, height: h)
    }
    func tiles(vertical: Bool) -> [CGRect] {
        windows.indices.map { vertical ? rect(0, $0, 1, windows.count) : rect($0, 0, windows.count, 1) }
    }
    func discrepancy() -> CGFloat {
        if let targetIndex {
            for (index, w) in windows.enumerated() {
                let overlap = w.frame.intersection(bounds)
                let visible = !w.isMiniaturized && !overlap.isNull && overlap.width > 8 && overlap.height > 8
                if visible != (index == targetIndex) { return 9999 }
            }
            if wantedFocus && !windows[targetIndex].isKeyWindow { return 9998 }
        }
        var actual = targetIndex.map { [windows[$0].frame] } ?? windows.map(\.frame)
        if mode == "workspace" && targetIndex == nil && !windows[0].isKeyWindow { return 9998 }
        if actual.count > 1 {
            if expected[0].minX == expected[1].minX {
                actual.sort { $0.minY > $1.minY }
            } else {
                actual.sort { $0.minX < $1.minX }
            }
        }
        var error: CGFloat = 0
        for (a, b) in zip(actual, expected) {
            error = max(
                error, abs(a.minX - b.minX), abs(a.minY - b.minY), abs(a.width - b.width),
                abs(a.height - b.height))
        }
        return error
    }
    func target(_ index: Int) {
        targetIndex = nil
        if mode == "snap" {
            expected = [
                [
                    rect(0, 0, 2, 1), rect(1, 0, 2, 1), rect(0, 0, 1, 2), rect(0, 1, 1, 2),
                    rect(0, 0, 2, 2), rect(1, 1, 2, 2), rect(1, 0, 2, 2), rect(0, 1, 2, 2),
                    rect(0, 0, 3, 1), rect(1, 0, 3, 1), rect(2, 0, 3, 1), area,
                ][index]
            ]
        } else if mode == "split" {
            expected = tiles(vertical: index == 0)
        } else {
            targetIndex = [1, 0, nil, 0, 1, 0, nil][index]
            expected = targetIndex == nil ? tiles(vertical: false) : [area]
        }
    }
    func usage(_ a: Usage, _ b: Usage, _ duration: UInt64) -> [String: Any] {
        [
            "ns": duration, "cpuNs": (b.user_ns - a.user_ns) + (b.kernel_ns - a.kernel_ns),
            "rss": b.resident_bytes, "footprint": b.footprint_bytes, "threads": b.threads,
            "wakeups": b.wakeups - a.wakeups, "pageins": b.pageins - a.pageins,
            "read": b.read_bytes - a.read_bytes, "written": b.written_bytes - a.written_bytes,
            "missing": a.unavailable + b.unavailable,
        ]
    }
    func idle(_ seconds: Int) async throws -> [[String: Any]] {
        var result: [[String: Any]] = []
        for _ in 0..<seconds * 2 {
            let start = now
            let before = measure_usage(child.processIdentifier, 0)
            try await Task.sleep(for: .milliseconds(500))
            try check()
            result.append(usage(before, measure_usage(child.processIdentifier, 0), now - start))
        }
        return result
    }
    func run() async throws {
        guard let screen = NSScreen.screens.first, NSScreen.screens.count == 1,
            let host = env["BENCH_HOST"], let name = env["BENCH_PRODUCT"],
            let file = env["BENCH_FILE"], let work = env["BENCH_HOME"],
            let count = Int(env["BENCH_COUNT"] ?? ""), (1...12).contains(count)
        else { throw Failure.setup }
        mode = env["BENCH_CASE"] ?? ""
        rounds = Int(env["BENCH_ROUNDS"] ?? "1") ?? 1
        let seconds = Int(env["BENCH_IDLE"] ?? "1") ?? 1
        area = screen.visibleFrame
        bounds = screen.frame
        for i in 0..<count {
            let w = NSWindow(
                contentRect: CGRect(x: 180 + i * 27, y: 180 + i * 17, width: 474, height: 330),
                styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
            w.collectionBehavior = [.fullScreenPrimary]
            w.isReleasedWhenClosed = false
            w.animationBehavior = .none
            w.delegate = self
            windows.append(w)
            w.orderFront(nil)
        }
        windows[0].makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        for _ in 0..<100 {
            if focused && windows[0].isKeyWindow { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        guard focused && NSApp.activationPolicy() == .accessory else { throw Failure.focus }
        let a = machine_load()
        try await Task.sleep(for: .seconds(1))
        let b = machine_load()
        let idleRatio = Double(b.idle - a.idle) / Double(b.ticks - a.ticks)
        let thermal = ProcessInfo.processInfo.thermalState.rawValue
        guard idleRatio >= 0.75 && b.pressure == 1 && thermal <= 1 else { throw Failure.load }
        child.executableURL = URL(fileURLWithPath: host)
        // LaunchServices applies this key when it opens an app. The driver
        // starts every host itself, so do the same for each product.
        let bundle = URL(fileURLWithPath: host).deletingLastPathComponent().deletingLastPathComponent()
        let info = NSDictionary(contentsOf: bundle.appendingPathComponent("Info.plist"))
        var settings = info?["LSEnvironment"] as? [String: String] ?? [:]
        settings.merge(
            [
                "HOME": work, "CFFIXED_USER_HOME": work, "TMPDIR": work + "/",
                "BENCH_CASE": mode, "BENCH_COUNT": String(count), "PATH": "/usr/bin:/bin",
            ], uniquingKeysWith: { _, own in own })
        child.environment = settings
        child.standardInput = commands
        child.standardOutput = ack
        let start = now
        try child.run()
        let fd = ack.fileHandleForReading.fileDescriptor
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        var buf = [UInt8](repeating: 0, count: 1024)
        var output = ""
        while now - start < 12_000_000_000 && !output.contains("READY\n") {
            try check()
            let len = read(fd, &buf, buf.count)
            if len > 0 { output += String(decoding: buf.prefix(len), as: UTF8.self) }
            try await Task.sleep(for: .milliseconds(1))
        }
        guard output.contains("READY\n") else { throw Failure.startup }
        if mode != "snap" {
            expected = tiles(vertical: false)
            while discrepancy() > 1 && now - start < 5_000_000_000 {
                try check()
                try await Task.sleep(for: .milliseconds(1))
            }
            if discrepancy() > 1 {
                print("Initial layout failed", windows.map(\.frame))
                throw Failure.unexpectedFrame
            }
        }
        let launch = now - start
        try await Task.sleep(for: .milliseconds(300))
        var idleSamples: [[String: Any]] = []
        let n = mode == "snap" ? 12 : mode == "split" ? 2 : 7
        for round in -1..<rounds {
            if round == 0 { idleSamples = try await idle(seconds) }
            for i in 0..<n {
                try check()
                target(i)
                let initial = discrepancy()
                first = nil
                matched = nil
                changes = 0
                last = 0
                let before = measure_usage(child.processIdentifier, 0)
                began = now
                observing = true
                commands.fileHandleForWriting.write(Data([UInt8(i)]))
                while now - began < 1_000_000_000 {
                    let elapsed = now - began
                    if matched == nil && discrepancy() <= 1 { matched = elapsed }
                    if matched != nil && elapsed >= 150_000_000 { break }
                    try await Task.sleep(for: .microseconds(matched == nil ? 400 : 2500))
                }
                observing = false
                let after = measure_usage(child.processIdentifier, 0)
                let delta = discrepancy()
                try check()
                let success = matched != nil && delta <= 1 && initial > 1 && first != nil
                if !success {
                    print(
                        "Failed target", round, i, "error", delta, "initial", initial, windows.map(\.frame),
                        windows.map(\.isKeyWindow))
                }
                if round >= 0 {
                    var row = usage(before, after, now - began)
                    row["round"] = round
                    row["index"] = i
                    row["ok"] = success
                    row["matchNs"] = matched ?? 0
                    row["firstNs"] = first ?? 0
                    row["lastNs"] = last
                    row["events"] = changes
                    row["error"] = delta
                    events.append(row)
                } else if !success {
                    throw Failure.unexpectedFrame
                }
            }
        }
        idleSamples += try await idle(seconds)
        let report: [String: Any] = [
            "product": name, "mode": mode, "windows": count, "rounds": rounds,
            "area": [area.width, area.height], "scale": screen.backingScaleFactor,
            "startupNs": launch, "idle": idleSamples, "trials": events, "cpuIdle": idleRatio,
            "pressure": b.pressure, "thermal": thermal, "endPressure": machine_load().pressure,
            "endThermal": ProcessInfo.processInfo.thermalState.rawValue,
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]).write(
            to: URL(fileURLWithPath: file), options: .atomic)
        print(
            name, mode, count, "success", events.filter { $0["ok"] as? Bool == true }.count, "of", events.count)
    }
}
