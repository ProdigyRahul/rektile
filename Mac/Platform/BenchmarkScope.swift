#if REKTILE_BENCHMARK
    import AppKit

    /// This path is absent from distributed builds. The fixture launches
    /// the host directly. Even a stale PID cannot select a different app.
    @MainActor
    final class BenchmarkScope {
        let manager: Controller
        let scratch: URL
        let parent: pid_t
        private var notified = false

        init() throws {
            guard Bundle.main.bundleIdentifier == "app.rektile.benchmark.host" else { exit(71) }
            guard
                let fixture = NSRunningApplication(processIdentifier: getppid()),
                fixture.bundleIdentifier == "app.rektile.benchmark.fixture", !fixture.isTerminated
            else { exit(72) }
            let launched = fixture.launchDate?.timeIntervalSince1970 ?? 0
            guard
                let path = ProcessInfo.processInfo.environment["REKTILE_BENCH_ROOT"],
                path.hasPrefix("/tmp/rektile-bench."), !path.contains("..")
            else { exit(74) }
            guard Accessibility.trusted else { exit(77) }
            let pid = fixture.processIdentifier
            parent = pid
            let directory = URL(fileURLWithPath: path)
            scratch = directory
            let desk = DesktopSource(
                applications: {
                    guard getppid() == pid, !fixture.isTerminated else { return [] }
                    return [
                        ApplicationInfo(
                            pid: pid, name: "Fixture", bundleID: "app.rektile.benchmark.fixture",
                            launched: launched, hidden: false)
                    ]
                }, frontmost: { NSWorkspace.shared.frontmostApplication?.processIdentifier }, activate: { _ in }
            )
            let instance = try Controller(
                store: SettingsStore(directory: directory), support: directory, desktop: desk)
            try instance.selectProfile(.rectangle)
            try instance.changeSnapping { profile in
                var options = profile.snapping
                options.allowLinks = true
                profile.snap = options
            }
            manager = instance
        }

        func readyIfSelected() {
            guard !notified, manager.isLive, manager.engine.selected != 0 else { return }
            notified = true
            try? Data("ready".utf8).write(to: scratch.appendingPathComponent("ready"), options: .atomic)
        }

        func start() {
            guard Accessibility.trusted else { exit(77) }
            manager.start()
            Task { [weak self] in
                let end = ContinuousClock.now.advanced(by: .seconds(600))
                while ContinuousClock.now < end, let self, self.parent == getppid() {
                    try? await Task.sleep(for: .seconds(2))
                }
                NSApp.terminate(nil)
            }
        }
    }
#endif
