import Foundation

extension Controller {
    var accessStatus: String {
        guard permissionGranted else { return "Required for tiling" }
        return accessScope == .chosenApps ? "Limited to chosen apps" : "Allowed"
    }

    func refreshAccess() {
        guard persistent else { return }
        let scope = access.scope
        guard scope != accessScope else {
            gestures.repair(self)
            swipes.repair(self)
            return
        }
        accessScope = scope
        gestures.configure(self)
        swipes.configure(self)
    }

    /// Returns the processes to leave alone. The answers are renewed after a
    /// launch and with each repair scan, not for every window event.
    func blockedProcesses(in apps: [ApplicationInfo], renew: Bool) -> Set<pid_t> {
        if renew || accessChecked.map({ .now - $0 >= .seconds(3) }) != false {
            accessChecked = .now
            refreshAccess()
            let ignored = Set(config.rules.filter { $0.behavior == .ignore }.map(\.bundleID))
            let blocked = accessScope.blocked(in: apps, ignoring: ignored, allows: access.allows)
            if blockedApps != blocked { blockedApps = blocked }
        }
        return Set(blockedApps.map(\.pid))
    }
}
