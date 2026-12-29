@main
struct IsolatedHost {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            let scope = ParentScope()
            scope.check()
            let processes = benchmarkPIDs.map {
                ApplicationInfo(
                    pid: $0, name: "Fixture", bundleID: "app.rektile.benchmark.fixture",
                    launched: NSRunningApplication(processIdentifier: $0)?.launchDate?.timeIntervalSince1970
                        ?? 0, hidden: false)
            }
            let source = DesktopSource(
                applications: { getppid() == scope.pid && !scope.parent.isTerminated ? processes : [] },
                frontmost: { scope.pid }, activate: { pid in if pid != scope.pid { exit(78) } })
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                let manager = try Controller(
                    store: SettingsStore(directory: tmp), support: tmp, desktop: source)
                if scope.mode == "snap" {
                    try manager.selectProfile(.rectangle)
                } else {
                    let data = Data(
                        "persistent-workspaces = ['1', '2']\n[mode.main.binding]\nalt-1 = 'workspace 1'\nalt-2 = 'workspace 2'\n"
                            .utf8)
                    try manager.useProfile(
                        InputProfile(keymap: .personal), imported: AeroProfile.parse(data), save: false)
                }
                manager.start()
                await manager.refreshTask?.value
                await manager.writeTask?.value
                guard manager.engine.tiles.count == scope.count else { exit(81) }
                scope.listen { index in
                    try manager.dispatch(scope.command(index), activate: scope.mode != "snap")
                }
            } catch { exit(80) }
        }
        app.run()
    }
}
