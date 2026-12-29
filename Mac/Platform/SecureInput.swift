import AppKit
import Carbon.HIToolbox
import RektileBlood

/// A password field or a terminal can ask macOS to keep typing private.
/// Until it lets go, some global shortcuts are typed instead of delivered.
struct SecureInput: Equatable {
    /// The app that macOS reports. It is the one in front, even when a
    /// background process asked, so present the name as a report only.
    var app: String?

    @MainActor static func current() -> Self? {
        guard IsSecureEventInputEnabled() else { return nil }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        // Not a documented key. Without it the notice has no name.
        let pid = (session?["kCGSSessionSecureInputPID"] as? NSNumber)?.int32Value ?? 0
        guard pid > 0, pid != getpid(), let app = NSRunningApplication(processIdentifier: pid),
            app.bundleIdentifier != "com.apple.loginwindow"
        else { return Self() }
        return Self(app: app.localizedName)
    }
}

extension Shortcut {
    var pausesInSecureInput: Bool {
        let text = Array(keys.utf8)
        return rt_pauses_in_secure_input(text, text.count) && blood_last_trap_code() == 0
    }
}

extension Controller {
    /// Runs with the repair timer and when a view that shows the notice
    /// opens. Without an affected shortcut there is nothing to report.
    func checkSecureInput() {
        var state = isLive && desktop.registersGlobalKeys ? desktop.secureInput() : nil
        if state != nil && !currentShortcuts.contains(where: \.pausesInSecureInput) { state = nil }
        if secureInput != state { secureInput = state }
    }
}
