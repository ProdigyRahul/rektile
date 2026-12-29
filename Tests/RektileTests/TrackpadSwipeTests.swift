import AppKit
import RektileBlood
import Testing

@testable import Rektile

@MainActor
struct TrackpadSwipeTests {
    private func fingers(_ count: Int, at x: CGFloat, phase: NSTouch.Phase = .moved) throws -> [rektile_Touch] {
        try (0..<count).map { i in
            try #require(
                rektile_Touch(
                    id: UInt64(i + 1), at: CGPoint(x: x + CGFloat(i) * 0.12, y: 0.5),
                    on: CGSize(width: 360, height: 230), phase: phase))
        }
    }

    @Test func swipesAreRecognizedAcrossTheBridge() throws {
        for count in [3, 4] {
            for natural in [true, false] {
                var gesture = rektile_Swipe()
                let setup = rektile_SwipeSetup(fingers: UInt64(count), natural: natural, pressed: false)
                let next = natural ? 1 : -1
                #expect(gesture.step(try fingers(count, at: 0.5, phase: .began), setup: setup) == 0)
                #expect(gesture.step(try fingers(count, at: 0.4), setup: setup) == 0)
                #expect(gesture.step(try fingers(count, at: 0.3), setup: setup) == next)
                #expect(gesture.step(try fingers(count, at: 0.1), setup: setup) == 0)
                #expect(gesture.step(try fingers(count, at: 0.1, phase: .ended), setup: setup) == 0)
                #expect(gesture.step(try fingers(count, at: 0.1, phase: .began), setup: setup) == 0)
                #expect(gesture.step(try fingers(count, at: 0.3), setup: setup) == -next)
            }
        }
    }

    @Test func fingersAreMeasuredOnTheTrackpad() throws {
        let size = CGSize(width: 360, height: 288)
        let touch = try #require(
            rektile_Touch(id: 5, at: CGPoint(x: 0.5, y: 0.25), on: size, phase: .stationary))
        #expect(touch.id == 5 && touch.x == 635 && touch.y == 254 && touch.phase == 1)
        let phases: [NSTouch.Phase] = [.began, .moved, .stationary, .ended, .cancelled]
        #expect(
            phases.map { rektile_Touch(id: 1, at: .zero, on: size, phase: $0)?.phase } == [0, 1, 1, 2, 3])
        #expect(rektile_Touch(id: 1, at: CGPoint(x: Double.nan, y: 0), on: size, phase: .began) == nil)
    }

    @Test func theTapExistsOnlyWhileItIsUseful() throws {
        let app = try Controller(persistent: false, desktop: DesktopSource(controlsPointer: true))
        // Only the state is read. No tap is created here.
        defer { app.mode = .preview }
        app.access.trusted = { true }
        app.mode = .live
        #expect(!TrackpadSwipes.wanted(by: app), "Off by default")
        try app.editSettings { $0.swipeFingers = 3 }
        #expect(TrackpadSwipes.wanted(by: app))
        for mode in [Controller.Mode.preview, .waiting, .paused] {
            app.mode = mode
            #expect(!TrackpadSwipes.wanted(by: app))
        }
        app.mode = .live
        app.accessScope = .chosenApps
        #expect(!TrackpadSwipes.wanted(by: app), "macOS would never send it an event")
        app.accessScope = .allApps
        app.access.trusted = { false }
        #expect(!TrackpadSwipes.wanted(by: app))
    }

    /// The port belongs to no tap, so macOS sends it nothing.
    @Test func aClosedOrDisabledTapIsNoticed() throws {
        let created = CFMachPortCreate(nil, { _, _, _, _ in }, nil, nil)
        let port = try #require(created)
        #expect(TrackpadSwipes.delivers(port, enabled: { _ in true }))
        #expect(!TrackpadSwipes.delivers(port, enabled: { _ in false }))
        CFMachPortInvalidate(port)
        #expect(!TrackpadSwipes.delivers(port, enabled: { _ in true }))
    }

    @Test func onlyRepeatedTimeoutsEndTheTap() {
        var timeouts = TapTimeouts()
        let start = ContinuousClock.now
        func allowed(_ seconds: Int) -> Bool { timeouts.allowsAnother(at: start + .seconds(seconds)) }
        #expect(allowed(0) && allowed(30))
        #expect(allowed(60), "The first one is long ago")
        #expect(allowed(125) && allowed(130))
        #expect(!allowed(140), "Three within a minute")
    }

    @Test func aSwipeStepsOnTheDisplayUnderThePointer() throws {
        let app = try Controller(persistent: false)
        let inside = CGPoint(x: 800, y: 450)
        // The preview has windows on the first four workspaces.
        #expect(app.engine.page == 1)
        app.stepWorkspace(forward: false, at: inside)
        #expect(app.engine.page == 1 && app.message == nil)
        app.stepWorkspace(forward: true, at: CGPoint(x: -5, y: 450))
        #expect(app.engine.page == 1)
        app.recording = "zoom"
        app.stepWorkspace(forward: true, at: inside)
        #expect(app.engine.page == 1)
        app.recording = nil
        for page: UInt64 in [2, 3, 4, 4] {
            app.stepWorkspace(forward: true, at: inside)
            #expect(app.engine.page == page && app.message == nil)
        }
        app.perform("undo")
        #expect(app.engine.page == 3)
    }

    @Test func theSettingIsSavedAndReloaded() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SettingsStore(directory: folder)
        let app = try Controller(store: store, support: folder)
        app.setSwipeFingers(4)
        #expect(try store.load().config.swipeFingers == 4)
        #expect(try Controller(store: store, support: folder).config.swipeFingers == 4)
        app.setSwipeFingers(2)
        #expect(app.config.swipeFingers == 4 && app.message?.contains("3 or 4 fingers") == true)
        app.setSwipeFingers(0)
        #expect(try store.load().config.swipeFingers == 0)
    }

    @Test func theHintFollowsTheTrackpadPreference() {
        func uses(_ fingers: Int, _ values: [String: Int]) -> Bool {
            SystemSwipe.uses(fingers: fingers) { key, domain in
                values[(domain.contains("Bluetooth") ? "external " : "") + key]
            }
        }
        let three = "TrackpadThreeFingerHorizSwipeGesture"
        #expect(uses(3, [:]) && uses(4, [:]), "macOS turns the swipe on by default")
        #expect(uses(3, [three: 2]) && !uses(3, [three: 0]) && !uses(3, [three: 1]))
        #expect(uses(3, [three: 0, "external " + three: 2]))
        #expect(!uses(4, ["TrackpadFourFingerHorizSwipeGesture": 0, three: 2]))
    }
}
