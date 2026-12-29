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
        /// A window moved or changed its size.
        case frame, size
        case screens, periodic
    }

    private var observers: [pid_t: AXObserver] = [:]
    /// Applications that did not accept every notification request.
    private(set) var unobserved: Set<pid_t> = []
    /// Applications that are being asked. The number tells an answer that is
    /// still wanted from one for an app that has left in the meantime.
    private var asking: [pid_t: Int] = [:]
    private var requests = 0
    /// Each attempt can block for the timeout, so do not repeat it at once.
    private var retry: [pid_t: ContinuousClock.Instant] = [:]
    /// Neither the main thread nor a placement may wait behind a busy app.
    private let queue = DispatchQueue(label: "app.rektile.observers", qos: .userInitiated)
    /// Replaced in tests.
    var subscribe: @Sendable (pid_t, UInt) -> Subscription = { Subscription(to: $0, context: $1) }
    var observed: Set<pid_t> { Set(observers.keys) }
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
        // scan also detects revocation or a late permission grant. The
        // controller leaves most of them out while nothing happens.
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
        asking = asking.filter { live.contains($0.key) }
        unobserved.formIntersection(live)
        retry = retry.filter { live.contains($0.key) }
        for app in apps
        where observers[app.pid] == nil && asking[app.pid] == nil
            && retry[app.pid].map({ $0 < .now }) != false
        {
            ask(app.pid)
        }
    }

    private func ask(_ pid: pid_t) {
        requests += 1
        asking[pid] = requests
        let context = UInt(bitPattern: Unmanaged.passUnretained(self).toOpaque())
        queue.async { [weak self, subscribe, request = requests] in
            let answer = subscribe(pid, context)
            Task { @MainActor [weak self] in self?.finish(pid, request, answer) }
        }
    }

    private func finish(_ pid: pid_t, _ request: Int, _ answer: Subscription) {
        // Releasing the observer of an app that has left ends its requests.
        guard asking[pid] == request else { return }
        asking[pid] = nil
        if answer.complete { unobserved.remove(pid) } else { unobserved.insert(pid) }
        retry[pid] = answer.observer == nil ? .now + .seconds(3) : nil
        guard let observer = answer.observer else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        observers[pid] = observer
        // A window can have opened after the last scan and before this.
        change?(.structure)
    }

    func stop() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        timer?.invalidate()
        timer = nil
        watch([])
    }

    fileprivate func receive(_ event: String, from element: AXUIElement) {
        switch event {
        case kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification:
            change?(.focus)
        case kAXWindowMovedNotification, kAXWindowResizedNotification:
            if writes?.contains(element) == true && NSEvent.pressedMouseButtons & 1 == 0 { return }
            change?(event == kAXWindowResizedNotification ? .size : .frame)
        default:
            change?(.structure)
        }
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

/// What came of asking one app to report changes of its windows. Only the
/// main thread uses the observer after that.
struct Subscription: @unchecked Sendable {
    /// Nil if the app did not answer in time.
    private(set) var observer: AXObserver?
    /// Whether the app accepted every request.
    private(set) var complete = false

    init(observer: AXObserver?, complete: Bool) {
        self.observer = observer
        self.complete = complete
    }

    init(to pid: pid_t, context: UInt) {
        var created: AXObserver?
        let error = AXObserverCreate(
            pid,
            { _, element, name, context in
                guard let context else { return }
                let monitor = Unmanaged<DesktopEvents>.fromOpaque(context).takeUnretainedValue()
                let event = name as String
                // The observer is only added to the main run loop.
                nonisolated(unsafe) let element = element
                MainActor.assumeIsolated { monitor.receive(event, from: element) }
            }, &created)
        guard error == .success, let created else { return }
        let element = AXUIElement.application(pid)
        let notifications = [
            kAXWindowCreatedNotification, kAXUIElementDestroyedNotification,
            kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
            kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
            kAXWindowMovedNotification, kAXWindowResizedNotification,
        ]
        complete = true
        for name in notifications {
            let status = AXObserverAddNotification(
                created, element, name as CFString, UnsafeMutableRawPointer(bitPattern: context))
            if status != .success && status != .notificationAlreadyRegistered { complete = false }
            if status == .cannotComplete || status == .apiDisabled { return }
        }
        observer = created
    }
}
