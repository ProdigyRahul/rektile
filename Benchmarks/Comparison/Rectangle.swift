@main
struct IsolatedHost {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            let scope = ParentScope()
            scope.check()
            let manager = WindowManager()
            let actions: [WindowAction] = [
                .leftHalf, .rightHalf, .topHalf, .bottomHalf, .topLeft, .bottomRight,
                .topRight, .bottomLeft, .firstThird, .centerThird, .lastThird, .maximize,
            ]
            let windows = benchmarkPIDs.flatMap { AccessibilityElement($0).windowElements ?? [] }
            guard windows.count == scope.count else { exit(81) }
            func place(_ action: WindowAction, _ window: AccessibilityElement) {
                manager.execute(ExecutionParameters(action, windowElement: window, preservesFocus: true))
            }
            Defaults.tileColumnsMaxWindows.value = scope.count
            Defaults.tileRowsMaxWindows.value = scope.count
            func tile(_ direction: MultiWindowManager.BandDirection) {
                guard let screen = NSScreen.screens.first else { exit(81) }
                let ids = windows.compactMap { $0.windowId }
                guard ids.count == scope.count else { exit(81) }
                let info = WindowUtil.getWindowList(ids: ids, forceRefresh: true)
                guard info.count == scope.count && info.allSatisfy({ benchmarkPIDs.contains($0.pid) }) else {
                    exit(81)
                }
                MultiWindowManager.tileWindowsInBands(
                    direction, focusedWindow: windows[0], windows: windows,
                    visibleWindowInfo: info, screen: screen, visibleFrame: screen.visibleFrame)
            }
            if scope.mode == "split" || scope.mode == "apps" { tile(.columns) }
            scope.listen { index in
                if scope.mode == "snap" {
                    place(actions[index], windows[0])
                } else if scope.mode == "split" || scope.mode == "apps" {
                    tile(index == 0 ? .rows : .columns)
                } else {
                    exit(82)
                }
            }
        }
        app.run()
    }
}
