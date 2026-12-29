import AppKit
import RektileBlood

/// Watches the trackpad for a swipe between workspaces. The tap only listens
/// and exists only while tiling runs with this setting on. The engine decides
/// what a swipe is.
@MainActor
final class TrackpadSwipes {
    private weak var controller: Controller?
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var gesture = rektile_Swipe()
    private var timeouts = TapTimeouts()

    /// With access to chosen apps macOS creates the tap, but never sends it
    /// an event. The setting says so instead.
    static func wanted(by owner: Controller) -> Bool {
        owner.isLive && owner.desktop.controlsPointer && owner.config.swipeFingers > 0
            && owner.permissionGranted && owner.accessScope == .allApps
    }

    func configure(_ owner: Controller) {
        guard Self.wanted(by: owner) else {
            stop()
            owner.swipesStopped = false
            return
        }
        gesture = rektile_Swipe()
        timeouts = TapTimeouts()
        guard port == nil else { return }
        // CGEventType has no public constant for gestures. Its values are
        // those of NSEvent, which does name this one.
        let mask = CGEventMask(NSEvent.EventTypeMask.gesture.rawValue)
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                eventsOfInterest: mask,
                callback: { _, type, event, userInfo in
                    if let userInfo {
                        let swipes = Unmanaged<TrackpadSwipes>.fromOpaque(userInfo).takeUnretainedValue()
                        MainActor.assumeIsolated { swipes.process(type, event) }
                    }
                    return Unmanaged.passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        else {
            owner.swipesStopped = true
            owner.notify("Trackpad swipes are unavailable. Keyboard controls still work.")
            return
        }
        controller = owner
        self.port = port
        self.source = source
        owner.swipesStopped = false
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    /// macOS can turn a tap off, or close it, without telling it. Asked with
    /// each repair scan, also after sleep.
    func repair(_ owner: Controller) {
        guard let port, !Self.delivers(port) else { return }
        stop()
        configure(owner)
    }

    static func delivers(
        _ port: CFMachPort, enabled: (CFMachPort) -> Bool = { CGEvent.tapIsEnabled(tap: $0) }
    ) -> Bool { CFMachPortIsValid(port) && enabled(port) }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
        controller = nil
    }

    private func process(_ type: CGEventType, _ event: CGEvent) {
        guard let owner = controller else { return }
        if type == .tapDisabledByTimeout, let port, timeouts.allowsAnother(at: .now) {
            // Samples are missing, so ignore what is left of this swipe.
            gesture.over = true
            CGEvent.tapEnable(tap: port, enable: true)
            return
        }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            stop()
            owner.swipesStopped = true
            owner.notify("macOS stopped trackpad swipes. Keyboard controls still work.")
            return
        }
        // Magnifying and rotating arrive here too, as other kinds of NSEvent.
        guard let sample = NSEvent(cgEvent: event), sample.type == .gesture else { return }
        let step = gesture.step(
            sample.allTouches().compactMap(rektile_Touch.init),
            setup: rektile_SwipeSetup(
                fingers: UInt64(owner.config.swipeFingers), natural: Self.naturalScrolling,
                pressed: NSEvent.pressedMouseButtons != 0))
        if step != 0 { owner.stepWorkspace(forward: step > 0, at: event.location) }
    }

    /// Natural scrolling in Trackpad settings, which is on unless turned off.
    private static var naturalScrolling: Bool {
        UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true
    }
}

/// macOS turns a tap off when Rektile was too busy to answer it. That can
/// happen now and then, but a tap that times out all the time stays off.
struct TapTimeouts {
    private var recent: [ContinuousClock.Instant] = []

    /// False for the third timeout within a minute.
    mutating func allowsAnother(at now: ContinuousClock.Instant) -> Bool {
        recent.removeAll { now - $0 >= .seconds(60) }
        recent.append(now)
        return recent.count < 3
    }
}

extension rektile_Swipe {
    /// 1 for the next workspace, -1 for the previous one, otherwise 0.
    mutating func step(_ touches: [rektile_Touch], setup: rektile_SwipeSetup) -> Int {
        var setup = setup
        let step = rt_swipe(&self, touches, touches.count, &setup)
        return blood_last_trap_code() == 0 ? Int(step) : 0
    }
}

extension rektile_Touch {
    /// A resting thumb or palm is not part of a gesture.
    init?(_ touch: NSTouch) {
        guard !touch.isResting else { return nil }
        self.init(
            id: UInt64(bitPattern: Int64(touch.identity.hash)), at: touch.normalizedPosition,
            on: touch.deviceSize, phase: touch.phase)
    }

    /// AppKit gives the size of the trackpad in points of 1/72 inch.
    init?(id: UInt64, at position: CGPoint, on size: CGSize, phase: NSTouch.Phase) {
        let (x, y) = (position.x * size.width, position.y * size.height)
        guard x.isFinite, y.isFinite, abs(x) < 100_000, abs(y) < 100_000 else { return nil }
        let state: UInt8 =
            switch phase {
            case .began: 0
            case .ended: 2
            case .cancelled: 3
            default: 1
            }
        self.init(
            id: id, x: Int64((x * 254 / 72).rounded()), y: Int64((y * 254 / 72).rounded()), phase: state)
    }
}

/// The swipe between full-screen apps in Trackpad settings. Its keys are not
/// documented, so this only decides whether to show a hint. Never write them.
enum SystemSwipe {
    private static let domains = [
        "com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad",
    ]

    static func uses(
        fingers: Int,
        read: (String, String) -> Any? = { key, domain in
            CFPreferencesCopyAppValue(key as CFString, domain as CFString)
        }
    ) -> Bool {
        let name = fingers == 3 ? "Three" : "Four"
        let values = domains.compactMap { read("Trackpad\(name)FingerHorizSwipeGesture", $0) as? Int }
        // Nothing is stored before the first change. The swipe is on then.
        return values.isEmpty || values.contains(2)
    }
}

extension Controller {
    func setSwipeFingers(_ count: Int) {
        do {
            try editSettings { $0.swipeFingers = count }
            swipes.configure(self)
        } catch { notify(error.localizedDescription) }
    }

    /// Show the nearest workspace with windows on the display at a point.
    func stepWorkspace(forward: Bool, at point: CGPoint) {
        guard recording == nil, let display = displays.first(where: { $0.bounds.contains(point) }) else {
            return
        }
        perform("step-workspace \(forward ? "next" : "prev") --screen-id \(display.id)", activate: true)
    }
}
