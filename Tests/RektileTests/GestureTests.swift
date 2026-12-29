import AppKit
import Testing

@testable import Rektile

/// Made-up events that are never posted. No event tap is created here.
@MainActor
struct GestureTests {
    private static let chord: CGEventFlags = [.maskControl, .maskCommand]

    private func layout() throws -> (model: Engine, a: CGPoint, b: CGPoint) {
        let app = try Controller(persistent: false)
        try app.selectProfile(.omarchy)
        let tiles = app.engine.visibleTiles.map { $0.frame.rect }
        try #require(tiles.count == 3)
        return (
            app.engine, CGPoint(x: tiles[0].midX, y: tiles[0].midY), CGPoint(x: tiles[1].midX, y: tiles[1].midY)
        )
    }

    private func event(_ type: CGEventType, _ point: CGPoint, _ flags: CGEventFlags = [], at time: Double = 1)
        throws -> CGEvent
    {
        let event = try #require(
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left))
        event.flags = flags
        event.timestamp = CGEventTimestamp(time * 1_000_000_000)
        return event
    }

    @Test func anAppSeesAWholeClickOrNothing() throws {
        let (model, a, b) = try layout()
        var filter = GestureFilter()
        var scene: Engine? = model
        func send(_ type: CGEventType, _ point: CGPoint, _ flags: CGEventFlags = [], at time: Double = 1) throws
            -> (taken: Bool, signal: GestureFilter.Signal?)
        {
            filter.handle(type, try event(type, point, flags, at: time)) { scene }
        }
        for flags in [[], .maskCommand, [.maskControl, .maskCommand, .maskShift]] as [CGEventFlags] {
            for type in [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] {
                #expect(try send(type, a, flags) == (false, nil))
            }
        }
        #expect(try send(.leftMouseDown, CGPoint(x: -50, y: 5), Self.chord) == (false, nil), "No window there")

        #expect(try send(.leftMouseDown, a, Self.chord) == (true, .press(a, resize: false)))
        #expect(try send(.leftMouseDragged, b, at: 1.1) == (true, .move(b)), "The keys may be let go")
        #expect(try send(.leftMouseDragged, a, at: 1.101) == (true, nil), "Sixty previews a second are enough")
        // Tiling is paused in the middle of the drag.
        scene = nil
        #expect(try send(.leftMouseUp, b) == (true, .release(b)))
        #expect(try send(.leftMouseUp, b) == (false, nil))
        #expect(try send(.leftMouseDown, a, Self.chord) == (false, nil))
        #expect(try send(.leftMouseUp, a, Self.chord) == (false, nil), "It passed with its press")

        // A second button ends the drag, but both buttons stay whole.
        scene = model
        #expect(try send(.rightMouseDown, a, Self.chord).signal == .press(a, resize: true))
        #expect(try send(.leftMouseDown, b) == (false, .cancel))
        #expect(try send(.rightMouseDragged, b, at: 2) == (true, nil))
        #expect(try send(.rightMouseUp, b) == (true, nil))
        #expect(try send(.leftMouseUp, b) == (false, nil))
        #expect(filter.held.isEmpty)
    }

    @Test func aMissedReleaseNeverLeavesADragBehind() throws {
        let (model, a, _) = try layout()
        for stillDown in [false, true] {
            var filter = GestureFilter()
            let press = try event(.leftMouseDown, a, Self.chord)
            #expect(filter.handle(.leftMouseDown, press) { model }.taken)
            #expect(filter.resume { _ in stillDown } == .cancel)
            #expect(filter.resume { _ in stillDown } == nil)
            let release = try event(.leftMouseUp, a)
            #expect(filter.handle(.leftMouseUp, release) { model } == (stillDown, nil))
        }
        var filter = GestureFilter()
        _ = filter.handle(.leftMouseDown, try event(.leftMouseDown, a, Self.chord)) { model }
        // The next press can only follow a release, even one nobody saw.
        #expect(filter.handle(.leftMouseDown, try event(.leftMouseDown, a)) { model } == (false, .cancel))
        #expect(filter.handle(.leftMouseUp, try event(.leftMouseUp, a)) { model } == (false, nil))
    }

    @Test func scrollingStepsOnceAndIsKeptFromTheApp() throws {
        let (model, _, _) = try layout()
        var filter = GestureFilter()
        func scroll(_ delta: Int32, _ flags: CGEventFlags, at time: Double, momentum: Int64 = 0) throws -> (
            taken: Bool, signal: GestureFilter.Signal?
        ) {
            let event = try #require(
                CGEvent(
                    scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: delta, wheel2: 0,
                    wheel3: 0))
            event.flags = flags
            event.timestamp = CGEventTimestamp(time * 1_000_000_000)
            event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            return filter.handle(.scrollWheel, event) { model }
        }
        #expect(try scroll(-20, [], at: 1) == (false, nil))
        #expect(try scroll(-20, Self.chord, at: 1) == (true, .scroll(next: true)))
        #expect(try scroll(-20, Self.chord, at: 1.1) == (true, nil))
        #expect(try scroll(20, Self.chord, at: 1.3) == (true, .scroll(next: false)))
        #expect(try scroll(20, Self.chord, at: 2, momentum: 2) == (true, nil))
    }

    /// The port belongs to no tap, so the events only come from the test.
    @Test func aBusyMainThreadGetsEverythingInOrderLater() async throws {
        let (model, a, b) = try layout()
        var received: [GestureFilter.Signal] = []
        let tap = GestureTap { received.append($0) }
        let created = CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil)
        let port = try #require(created)
        #expect(tap.start(port))
        tap.publish(model)
        let steps: [(CGEventType, CGPoint, CGEventFlags)] = [
            (.leftMouseDown, a, Self.chord), (.leftMouseDragged, a, []), (.leftMouseDragged, b, []),
            (.leftMouseUp, b, []), (.leftMouseDown, b, []), (.leftMouseUp, b, []),
            (.rightMouseDown, b, Self.chord),
        ]
        nonisolated(unsafe) let events = try steps.enumerated().map {
            ($1.0, try event($1.0, $1.1, $1.2, at: Double($0 + 1)))
        }
        func answers(_ range: Range<Int>) -> [Bool] {
            nonisolated(unsafe) var taken: [Bool] = []
            let done = DispatchSemaphore(value: 0)
            Thread.detachNewThread {
                taken = events[range].map { tap.process($0.0, $0.1) }
                done.signal()
            }
            // Waits on the main thread, as if Rektile was busy.
            return done.wait(timeout: .now() + 2) == .success ? taken : []
        }
        #expect(answers(0..<7) == [true, true, true, true, false, false, true])
        #expect(received.isEmpty)
        for _ in 0..<100 where received.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(received == [.press(a, resize: false), .move(b), .release(b), .press(b, resize: true)])

        // The tap goes away only after the button it holds.
        tap.retire()
        try await Task.sleep(for: .milliseconds(30))
        #expect(CFMachPortIsValid(port))
        let release = try event(.rightMouseUp, b)
        #expect(tap.process(.rightMouseUp, release) && !CFMachPortIsValid(port))
        try await Task.sleep(for: .milliseconds(30))
        #expect(received.count == 4)

        // Without one, its own thread closes it at once.
        let idle = GestureTap { _ in }
        let second = CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil)
        let input = try #require(second)
        #expect(idle.start(input))
        try await Task.sleep(for: .milliseconds(20))
        idle.retire()
        for _ in 0..<100 where CFMachPortIsValid(input) { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!CFMachPortIsValid(input))
    }

    @Test func aTapThatMacOSClosedIsReplaced() async throws {
        let tap = GestureTap { _ in }
        let created = CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil)
        let port = try #require(created)
        #expect(tap.start(port))
        try await Task.sleep(for: .milliseconds(20))
        #expect(tap.repair(), "Its thread still listens")
        CFMachPortInvalidate(port)
        for _ in 0..<100 where tap.repair() { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!tap.repair())
        tap.retire()
    }
}
