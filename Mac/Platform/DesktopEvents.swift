import AppKit
import ApplicationServices

@MainActor
final class DesktopEvents: NSObject {
    enum Reason: Equatable {
        case focus
        case activation(pid_t)
        /// Windows opened, closed, minimized or came back.
        case structure
        /// The set of applications or their hidden state changed.
        case applications
        case frame, screens, periodic
    }

    private var observers: [pid_t: AXObserver] = [:]
    /// Applications that did not accept every notification request.
    private(set) var unobserved: Set<pid_t> = []
    /// Each attempt can block for the timeout, so do not repeat it at once.
    private var retry: [pid_t: ContinuousClock.Instant] = [:]
    private var timer: Timer?
    var writes: FrameWrites?
    var change: ((Reason) -> Void)?
    var hide: ((NSRunningApplication) -> Void)?
    var logout: (() -> Void)?
    var space: (() -> Void)?

    func start() {
        stop()
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(activation(_:)), name: NSWorkspace.didActivateApplicationNotification,
            object: nil)
        workspace.addObserver(
            self, selector: #selector(hidden(_:)), name: NSWorkspace.didHideApplicationNotification, object: nil
        )
        workspace.addObserver(
            self, selector: #selector(loggingOut), name: NSWorkspace.willPowerOffNotification, object: nil)
        for name in [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.didWakeNotification,
        ] {
            workspace.addObserver(self, selector: #selector(applications), name: name, object: nil)
        }
        workspace.addObserver(
            self, selector: #selector(spaces), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(screens), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        // Some apps don't publish all AX events. A low-frequency repair
        // scan also detects revocation or a late permission grant.
        let timer = Timer(
            timeInterval: 4, target: self, selector: #selector(periodic), userInfo: nil, repeats: true)
        timer.tolerance = 0.6
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func watch(_ apps: [ApplicationInfo]) {
        let live = Set(apps.map(\.pid))
        for (pid, observer) in observers where !live.contains(pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            observers[pid] = nil
        }
        unobserved.formIntersection(live)
        retry = retry.filter { live.contains($0.key) }
        for app in apps where observers[app.pid] == nil && retry[app.pid].map({ $0 < .now }) != false {
            var observer: AXObserver?
            let error = AXObserverCreate(
                app.pid,
                { _, element, name, context in
                    guard let context else { return }
                    let monitor = Unmanaged<DesktopEvents>.fromOpaque(context).takeUnretainedValue()
                    let event = name as String
                    MainActor.assumeIsolated {
                        switch event {
                        case kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification:
                            monitor.change?(.focus)
                        case kAXWindowMovedNotification, kAXWindowResizedNotification:
                            if monitor.writes?.contains(element) == true && NSEvent.pressedMouseButtons & 1 == 0
                            {
                                return
                            }
                            monitor.change?(.frame)
                        default:
                            monitor.change?(.structure)
                        }
                    }
                }, &observer)
            guard error == .success, let observer else {
                unobserved.insert(app.pid)
                continue
            }
            unobserved.remove(app.pid)
            let element = AXUIElement.application(app.pid)
            let notifications = [
                kAXWindowCreatedNotification, kAXUIElementDestroyedNotification,
                kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
                kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
                kAXWindowMovedNotification, kAXWindowResizedNotification,
            ]
            var answered = true
            for name in notifications {
                let status = AXObserverAddNotification(
                    observer, element, name as CFString, Unmanaged.passUnretained(self).toOpaque())
                if status != .success && status != .notificationAlreadyRegistered { unobserved.insert(app.pid) }
                if status == .cannotComplete || status == .apiDisabled {
                    answered = false
                    break
                }
            }
            retry[app.pid] = answered ? nil : .now + .seconds(3)
            guard answered else { continue }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            observers[app.pid] = observer
        }
    }

    func stop() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        timer?.invalidate()
        timer = nil
        watch([])
    }

    @objc private func hidden(_ notification: Notification) {
        if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
            hide?(app)
        }
        change?(.applications)
    }

    @objc private func activation(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        else {
            change?(.focus)
            return
        }
        change?(.activation(app.processIdentifier))
    }
    @objc private func applications() { change?(.applications) }
    @objc private func spaces() {
        space?()
        change?(.applications)
    }
    @objc private func loggingOut() { logout?() }
    @objc private func screens() { change?(.screens) }
    @objc private func periodic() { change?(.periodic) }
}
