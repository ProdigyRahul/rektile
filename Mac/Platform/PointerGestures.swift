import AppKit
import RektileBlood

/// Only mouse buttons and scrolling take part, and only with ⌃⌘ held.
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

/// The part of the gestures that needs the main actor. `GestureTap` decides
/// alone which events they are, so a busy main thread delays nobody else.
@MainActor
final class PointerGestures: NSObject {
    private weak var controller: Controller?
    private var tap: GestureTap?
    private var drag: PointerDrag?
    private let footprint = WindowFootprint()

    func configure(_ owner: Controller) {
        stop()
        guard owner.isLive, owner.desktop.controlsPointer, owner.input.usesGestures,
            owner.permissionGranted,
            // macOS creates this tap for access to chosen apps too, but then
            // never sends it an event. Shortcut settings say so instead.
            owner.accessScope == .allApps
        else { return }
        guard let tap = GestureTap.create(receive: { [weak self] in self?.receive($0) }) else {
            owner.notify("Modifier drags are unavailable. Keyboard controls still work.")
            return
        }
        controller = owner
        self.tap = tap
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(publish), name: name, object: nil)
        }
        follow(tap)
    }

    func repair(_ owner: Controller) {
        if let tap, !tap.repair() { configure(owner) }
    }

    func stop() {
        cancel()
        NotificationCenter.default.removeObserver(self)
        tap?.retire()
        tap = nil
        controller = nil
    }

    /// Tell the tap about the layout, and again after every change to it.
    private func follow(_ tap: GestureTap) {
        guard tap === self.tap else { return }
        withObservationTracking {
            publish()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.follow(tap) }
        }
    }

    @objc private func publish() {
        guard let tap, let owner = controller else { return }
        // Read all of it every time, or a change of the rest goes unnoticed.
        let (scene, live, mode, recording) = (owner.engine, owner.isLive, owner.bindingMode, owner.recording)
        tap.publish(live && mode == "main" && recording == nil && !NSApp.isActive ? scene : nil)
    }

    private func cancel() {
        footprint.hide()
        drag = nil
    }

    /// The layout can have changed since the tap took the event. A press that
    /// finds no window any more, or a release after a change, does nothing.
    private func receive(_ signal: GestureFilter.Signal) {
        guard let owner = controller, owner.isLive else { return }
        switch signal {
        case .press(let point, let resize):
            cancel()
            drag = PointerDrag(model: owner.engine, point: point, resize: resize, revision: owner.revision)
        case .move(let point):
            if let target = drag?.target(at: point, model: owner.engine, revision: owner.revision) {
                footprint.show(target)
            } else {
                footprint.hide()
            }
        case .release(let point):
            let command = drag?.command(at: point, revision: owner.revision)
            cancel()
            if let command { owner.perform(command, activate: true) }
        case .cancel: cancel()
        case .scroll(let next):
            owner.perform("workspace --wrap-around " + (next ? "next" : "prev"), activate: true)
        }
    }
}
