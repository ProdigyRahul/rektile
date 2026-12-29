import ApplicationServices

/// Tells a window that was just opened from one that was only out of sight:
/// minimized or fullscreen when tiling began, in a hidden app, or on another
/// macOS Space. All of those were open before.
struct OpenedWindows {
    private var running: Set<pid_t>?
    /// Apps whose next list of windows says what was open already.
    private var unread: Set<pid_t> = []
    private var earlier: [pid_t: [AXUIElement]] = [:]

    /// Everything that is open at the next scan counts as open before.
    mutating func startOver() { self = Self() }

    /// An app that was launched since the last scan has only new windows,
    /// unless they are hidden for now.
    mutating func follow(_ apps: [ApplicationInfo]) {
        for app in apps where running?.contains(app.pid) != true && (running == nil || app.hidden) {
            unread.insert(app.pid)
        }
        let pids = Set(apps.map(\.pid))
        running = pids
        unread.formIntersection(pids)
        earlier = earlier.filter { pids.contains($0.key) }
    }

    /// Nobody looks at the windows of an app with an Ignore rule. Those it
    /// has when the rule goes were open before.
    mutating func ignore(_ pid: pid_t) { unread.insert(pid) }

    mutating func read(_ windows: [AXUIElement], of pid: pid_t) {
        if unread.remove(pid) != nil { earlier[pid] = windows }
    }

    func contains(_ window: AXUIElement, of pid: pid_t) -> Bool {
        earlier[pid]?.contains { CFEqual($0, window) } != true
    }
}
