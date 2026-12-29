import AppKit
import RektileBlood

/// Only mouse buttons and scrolling participate in the Omarchy profile.
/// A complete drag owns a single window ID. Its preview is disposable and
/// the host commits one undoable operation at mouse-up.
struct PointerDrag {
    let window: UInt64
    let start: CGPoint
    let resize: Bool
    let revision: UInt64

    init?(model: Engine, point: CGPoint, resize: Bool, revision: UInt64) {
        guard Self.accepts(point) else { return nil }
        let id = model.window(at: point)
        guard id != 0 else { return nil }
        window = id
        start = point
        self.resize = resize
        self.revision = revision
    }

    private static func accepts(_ point: CGPoint) -> Bool {
        point.x.isFinite && point.y.isFinite && abs(point.x) <= 2_000_000 && abs(point.y) <= 2_000_000
    }

    func command(at point: CGPoint, revision: UInt64) -> String? {
        guard revision == self.revision, Self.accepts(point) else { return nil }
        let mode = resize ? "resize" : "move"
        let coords = [start.x, start.y, point.x, point.y].map { String(Int(floor($0))) }.joined(separator: " ")
        return "grab \(mode) \(coords) --window-id \(window)"
    }

    func target(at point: CGPoint, model: Engine, revision: UInt64) -> CGRect? {
        guard let action = command(at: point, revision: revision) else { return nil }
        var next = model
        do { try next.execute(action) } catch { return nil }
        return next.tiles.first { $0.id == window && !$0.state.concealed }?.frame.rect
    }
}

@MainActor
final class PointerGestures {
    private weak var controller: Controller?
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var drag: PointerDrag?
    private var lastScroll: TimeInterval = 0
    private var lastFrame: TimeInterval = 0
    private let footprint = WindowFootprint()

    func configure(_ owner: Controller) {
        stop()
        guard owner.isLive, owner.desktop.controlsPointer, owner.input.keymap == .omarchy,
            owner.input.gestures != false, owner.permissionGranted,
            // macOS creates this tap for access to chosen apps too, but then
            // never sends it an event. Shortcut settings say so instead.
            owner.accessScope == .allApps
        else { return }
        let events: [CGEventType] = [
            .leftMouseDown, .leftMouseDragged, .leftMouseUp,
            .rightMouseDown, .rightMouseDragged, .rightMouseUp, .scrollWheel,
        ]
        let mask = events.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap,
                options: .defaultTap, eventsOfInterest: mask,
                callback: { _, type, event, userInfo in
                    guard let userInfo else { return Unmanaged.passUnretained(event) }
                    let gestures = Unmanaged<PointerGestures>.fromOpaque(userInfo).takeUnretainedValue()
                    let handled = MainActor.assumeIsolated { gestures.process(type, event) }
                    return handled ? nil : Unmanaged.passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        else {
            owner.notify("Modifier drags are unavailable. Keyboard controls still work.")
            return
        }
        controller = owner
        self.port = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func stop() {
        cancel()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
        controller = nil
    }

    private func cancel() {
        footprint.hide()
        drag = nil
    }

    private func process(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            cancel()
            if type == .tapDisabledByTimeout, let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        guard let owner = controller, owner.isLive else { return false }
        let now = TimeInterval(event.timestamp) / 1_000_000_000
        if let drag {
            let expectedUp: CGEventType = drag.resize ? .rightMouseUp : .leftMouseUp
            let expectedMove: CGEventType = drag.resize ? .rightMouseDragged : .leftMouseDragged
            if type == expectedUp {
                cancel()
                if let command = drag.command(at: event.location, revision: owner.revision) {
                    owner.perform(command, activate: true)
                }
                return true
            }
            if type == expectedMove {
                if now - lastFrame >= 1.0 / 60 {
                    lastFrame = now
                    if let target = drag.target(
                        at: event.location, model: owner.engine, revision: owner.revision)
                    {
                        footprint.show(target)
                    } else {
                        footprint.hide()
                    }
                }
                return true
            }
            if type == .leftMouseDown || type == .rightMouseDown { cancel() } else { return false }
        }
        guard !NSApp.isActive, owner.bindingMode == "main", owner.recording == nil,
            event.flags.intersection([.maskControl, .maskCommand, .maskAlternate, .maskShift]) == [
                .maskControl, .maskCommand,
            ]
        else { return false }
        if type == .scrollWheel {
            let delta = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
            guard delta != 0 else { return false }
            if event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 && now - lastScroll > 0.22 {
                lastScroll = now
                owner.perform("workspace --wrap-around " + (delta > 0 ? "prev" : "next"), activate: true)
            }
            return true
        }
        guard type == .leftMouseDown || type == .rightMouseDown else { return false }
        drag = PointerDrag(
            model: owner.engine, point: event.location, resize: type == .rightMouseDown,
            revision: owner.revision)
        return drag != nil
    }
}
