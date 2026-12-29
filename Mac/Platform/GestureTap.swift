import CoreGraphics
import Foundation
import RektileBlood
import os

/// Decides which mouse events belong to a gesture. A button that was taken
/// from an app when it went down stays taken until it is released, whatever
/// happens in between. So no app ever sees half a click.
struct GestureFilter {
    enum Button: CaseIterable { case left, right }

    enum Signal: Equatable {
        case press(CGPoint, resize: Bool)
        case move(CGPoint)
        case release(CGPoint)
        case cancel
        case scroll(next: Bool)
    }

    private(set) var held: Set<Button> = []
    /// The button of the drag that is still wanted.
    private var dragging: Button?
    private var lastMove: TimeInterval = 0
    private var lastScroll: TimeInterval = 0

    /// `scene` is the layout if gestures are allowed right now. It is only
    /// asked for when an event has the modifiers of a gesture.
    mutating func handle(_ type: CGEventType, _ event: CGEvent, scene: () -> Engine?) -> (
        taken: Bool, signal: Signal?
    ) {
        let time = TimeInterval(event.timestamp) / 1_000_000_000
        switch type {
        case .leftMouseDown: return press(.left, event, scene: scene)
        case .rightMouseDown: return press(.right, event, scene: scene)
        case .leftMouseDragged: return move(.left, to: event.location, at: time)
        case .rightMouseDragged: return move(.right, to: event.location, at: time)
        case .leftMouseUp: return release(.left, at: event.location)
        case .rightMouseUp: return release(.right, at: event.location)
        case .scrollWheel: return scroll(event, at: time, scene: scene)
        default: return (false, nil)
        }
    }

    private static func isGesture(_ event: CGEvent) -> Bool {
        event.flags.intersection([.maskControl, .maskCommand, .maskAlternate, .maskShift]) == [
            .maskControl, .maskCommand,
        ]
    }

    private mutating func press(_ button: Button, _ event: CGEvent, scene: () -> Engine?) -> (Bool, Signal?) {
        // A button cannot go down twice, so its last release was missed.
        held.remove(button)
        let ended: Signal? = dragging == nil ? nil : .cancel
        dragging = nil
        let resize = button == .right
        guard Self.isGesture(event), let model = scene(),
            PointerDrag(model: model, point: event.location, resize: resize, revision: 0) != nil
        else { return (false, ended) }
        held.insert(button)
        dragging = button
        lastMove = 0
        return (true, .press(event.location, resize: resize))
    }

    private mutating func move(_ button: Button, to point: CGPoint, at time: TimeInterval) -> (Bool, Signal?) {
        guard held.contains(button) else { return (false, nil) }
        guard dragging == button, time - lastMove >= 1.0 / 60 else { return (true, nil) }
        lastMove = time
        return (true, .move(point))
    }

    private mutating func release(_ button: Button, at point: CGPoint) -> (Bool, Signal?) {
        guard held.remove(button) != nil else { return (false, nil) }
        guard dragging == button else { return (true, nil) }
        dragging = nil
        return (true, .release(point))
    }

    private mutating func scroll(_ event: CGEvent, at time: TimeInterval, scene: () -> Engine?) -> (
        Bool, Signal?
    ) {
        let delta = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        guard delta != 0, dragging == nil, Self.isGesture(event), scene() != nil else { return (false, nil) }
        guard event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0, time - lastScroll > 0.22
        else { return (true, nil) }
        lastScroll = time
        return (true, .scroll(next: delta < 0))
    }

    /// Events went past the tap. Only keep a button that is still down.
    mutating func resume(pressed: (Button) -> Bool) -> Signal? {
        held = held.filter(pressed)
        defer { dragging = nil }
        return dragging == nil ? nil : .cancel
    }
}

/// An event tap for clicks and scrolls on a thread of its own. macOS holds
/// each of them back from every app until the tap has answered, so the tap
/// must never wait for the main thread. It answers with what the main actor
/// published last, and hands over the gestures in the order they happened.
final class GestureTap: @unchecked Sendable {
    private struct Shared {
        var scene: Engine?
        var signals: [GestureFilter.Signal] = []
        var loop: CFRunLoop?
        var retired = false
        var ended = false
    }

    private let shared = OSAllocatedUnfairLock(uncheckedState: Shared())
    private let receive: @MainActor (GestureFilter.Signal) -> Void
    // Once the thread runs, nothing else uses these two.
    private var filter = GestureFilter()
    private var port: CFMachPort?

    init(receive: @escaping @MainActor (GestureFilter.Signal) -> Void) { self.receive = receive }

    /// Nil if macOS refuses the tap.
    static func create(receive: @escaping @MainActor (GestureFilter.Signal) -> Void) -> GestureTap? {
        let tap = GestureTap(receive: receive)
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
                    let tap = Unmanaged<GestureTap>.fromOpaque(userInfo).takeUnretainedValue()
                    return tap.process(type, event) ? nil : Unmanaged.passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(tap).toOpaque()),
            tap.start(port)
        else { return nil }
        return tap
    }

    func start(_ port: CFMachPort) -> Bool {
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }
        self.port = port
        nonisolated(unsafe) let input = source
        // The thread keeps the tap alive for as long as it can be called.
        let thread = Thread { self.run(input) }
        thread.name = "app.rektile.gestures"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    /// The layout that gestures refer to, or nil while there are none.
    func publish(_ scene: Engine?) { shared.withLock { $0.scene = scene } }

    /// Ends the tap. If a gesture holds a button, it first waits for the
    /// release, which would otherwise reach an app that never saw the click.
    func retire() {
        let loop = shared.withLockUnchecked { state in
            state.scene = nil
            state.retired = true
            return state.loop
        }
        guard let loop else { return }
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { self.closeIfDone() }
        CFRunLoopWakeUp(loop)
    }

    /// macOS can turn a tap off, or close it, without telling it. Asked with
    /// each repair scan. False if only a new tap helps.
    func repair() -> Bool {
        let (loop, ended) = shared.withLockUnchecked { ($0.loop, $0.ended) }
        guard !ended else { return false }
        guard let loop else { return true }
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) {
            guard let port = self.port, !CGEvent.tapIsEnabled(tap: port) else { return }
            self.resume(port)
        }
        CFRunLoopWakeUp(loop)
        return true
    }

    /// Buttons may have been released while the tap was off.
    private func resume(_ port: CFMachPort?) {
        send(
            filter.resume {
                CGEventSource.buttonState(.combinedSessionState, button: $0 == .left ? .left : .right)
            })
        if let port { CGEvent.tapEnable(tap: port, enable: true) }
        closeIfDone()
    }

    private func run(_ source: CFRunLoopSource) {
        blood_thread_enter()
        defer { blood_thread_leave() }
        let loop = CFRunLoopGetCurrent()
        CFRunLoopAddSource(loop, source, .commonModes)
        shared.withLockUnchecked { $0.loop = loop }
        closeIfDone()
        // Returns when closing the port has removed its only source.
        CFRunLoopRun()
        shared.withLockUnchecked { ($0.loop, $0.ended) = (nil, true) }
    }

    private func closeIfDone() {
        guard filter.held.isEmpty, shared.withLock({ $0.retired }), let port else { return }
        CFMachPortInvalidate(port)
        self.port = nil
    }

    /// Whether to keep the event from the app. Runs on the tap's thread.
    func process(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            resume(type == .tapDisabledByTimeout ? port : nil)
            return false
        }
        let answer = filter.handle(type, event) { shared.withLock { $0.scene } }
        send(answer.signal)
        closeIfDone()
        return answer.taken
    }

    /// The main actor takes everything that is waiting at once. While it is
    /// busy, only the latest position of a drag is worth keeping.
    private func send(_ signal: GestureFilter.Signal?) {
        guard let signal else { return }
        let first = shared.withLock { state in
            let empty = state.signals.isEmpty
            if case .move = signal, case .move? = state.signals.last { state.signals.removeLast() }
            state.signals.append(signal)
            return empty
        }
        guard first else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { self.deliver() } }
    }

    @MainActor private func deliver() {
        let signals = shared.withLock { state in
            defer { state.signals = [] }
            return state.retired ? [] : state.signals
        }
        signals.forEach(receive)
    }
}
