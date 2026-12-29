import AppKit
import RektileBlood
import SwiftUI

/// Where a dragged window goes when it is released.
enum DropTarget: Equatable {
    case edge(EdgeTarget)
    case zone(DropZone)

    func plan(_ current: Engine, for id: UInt64, catalog: [Shortcut]) throws -> Engine {
        switch self {
        case .edge(let edge): try edge.plan(current, for: id, catalog: catalog)
        case .zone(let zone): try current.placing(id, by: zone.action, on: zone.display)
        }
    }
}

extension Engine {
    /// A copy in which an action has placed one window on a display.
    func placing(_ id: UInt64, by action: String, on display: UInt64) throws -> Engine {
        guard let page = screens.first(where: { $0.id == display })?.page, page != 0,
            tiles.contains(where: { $0.id == id && !$0.sleeping })
        else { throw EngineError.unavailable }
        var next = self
        try next.execute("place-frame \(action) --window-id \(id) --screen-id \(display)")
        if next.selected != id { try next.execute("raise \(id)") }
        return next
    }
}

/// The panel never accepts input. The engine plans a copy only when the
/// pointer changes zones. Mouse coordinates live for the duration of a drag.
struct EdgeTarget: Equatable {
    let display: UInt64
    let ordinal: UInt64

    static func at(_ point: CGPoint, displays: [Display], prior: EdgeTarget?) -> Self? {
        guard point.x.isFinite, point.y.isFinite,
            let display = displays.first(where: { $0.bounds.contains(point) })
        else { return nil }
        var frame = Frame(display.bounds)
        let last = prior?.display == display.id ? prior?.ordinal ?? 0 : 0
        let index = rt_snap_edge(&frame, Int64(floor(point.x)), Int64(floor(point.y)), last)
        guard blood_last_trap_code() == 0, (1...144).contains(index) else { return nil }
        return EdgeTarget(display: display.id, ordinal: index)
    }

    func plan(_ current: Engine, for id: UInt64, catalog: [Shortcut]) throws -> Engine {
        guard ordinal > 0, ordinal <= catalog.count else { throw EngineError.unavailable }
        let action = catalog[Int(ordinal - 1)].command.dropFirst("snap ".count)
        return try current.placing(id, by: String(action), on: display)
    }
}

@MainActor
final class EdgeSnapping {
    private let footprint: WindowFootprint
    let overlay: ZoneOverlay
    private var task: Task<Void, Never>?
    private(set) var target: DropTarget?
    /// The zones on the display under the pointer.
    private var zones: (display: UInt64, all: [DropZone])?
    /// A window whose border is dragged is not looking for a place.
    private(set) var isResizing = false
    private var resizedAt = ContinuousClock.now

    /// Tests draw nothing that can be seen.
    init(alpha: CGFloat = 1) {
        footprint = WindowFootprint(alpha: alpha)
        overlay = ZoneOverlay(alpha: alpha)
    }

    private func takesPart(_ controller: Controller) -> Bool {
        controller.isLive && (controller.input.snapEdges || controller.input.snapping.zones != nil)
    }

    func begin(_ controller: Controller) {
        guard task == nil, controller.desktop.controlsPointer, takesPart(controller) else { return }
        (target, isResizing) = (nil, false)
        task = Task { [weak self, weak controller] in
            while !Task.isCancelled, NSEvent.pressedMouseButtons & 1 != 0 {
                guard let self, let controller, self.takesPart(controller) else { break }
                if let point = CGEvent(source: nil)?.location {
                    self.update(controller, at: point, shift: NSEvent.modifierFlags.contains(.shift))
                }
                try? await Task.sleep(for: .milliseconds(20))
            }
            if !Task.isCancelled {
                self?.hide()
                self?.task = nil
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        hide()
        (target, zones, isResizing) = (nil, nil, false)
    }

    /// The left and top borders also report moves, each next to a change of
    /// size. Moves alone mean that the window only changed its size once, as
    /// some do when they are dragged off.
    func report(resized: Bool, at now: ContinuousClock.Instant = .now) {
        if resized {
            (isResizing, resizedAt) = (true, now)
        } else if now - resizedAt > .milliseconds(300) {
            isResizing = false
        }
    }

    private func hide() {
        footprint.hide()
        overlay.hide()
    }

    /// The target when the mouse button goes up. ⇧ may be let go of at the
    /// same moment, so a zone that was just marked still counts.
    func drop(at point: CGPoint, on controller: Controller) -> DropTarget? {
        if case .zone = target { return target }
        return controller.input.snapEdges ? edge(at: point, on: controller) : nil
    }

    private func edge(at point: CGPoint, on controller: Controller) -> DropTarget? {
        var prior: EdgeTarget?
        if case .edge(let last) = target { prior = last }
        return EdgeTarget.at(point, displays: controller.displays, prior: prior).map(DropTarget.edge)
    }

    func update(_ controller: Controller, at point: CGPoint, shift: Bool) {
        guard !isResizing else {
            target = nil
            return hide()
        }
        if shift, controller.input.snapping.zones != nil {
            footprint.hide()
            guard let display = controller.displays.first(where: { $0.bounds.contains(point) }) else { return }
            if zones?.display != display.id { zones = (display.id, controller.dropZones(on: display.id)) }
            let all = zones?.all ?? []
            let zone = DropZone.under(point, in: all)
            target = zone.map(DropTarget.zone)
            return overlay.show(all, marked: zone, on: display)
        }
        overlay.hide()
        if case .zone = target { target = nil }
        guard controller.input.snapEdges else { return }
        let next = edge(at: point, on: controller)
        guard next != target else { return }
        target = next
        guard let next,
            let planned = try? next.plan(
                controller.engine, for: controller.engine.selected, catalog: controller.snapLayer.items),
            let rect = planned.selectedTile?.frame.rect
        else {
            footprint.hide()
            return
        }
        footprint.show(rect)
    }
}

@MainActor
final class WindowFootprint {
    private var panel: NSPanel?
    private let alpha: CGFloat

    init(alpha: CGFloat = 1) { self.alpha = alpha }

    func hide() { panel?.orderOut(nil) }

    func show(_ rect: CGRect) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        if panel == nil {
            let view = NSPanel(
                contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false)
            view.isReleasedWhenClosed = false
            view.alphaValue = alpha
            view.isOpaque = false
            view.backgroundColor = .clear
            view.hasShadow = false
            view.ignoresMouseEvents = true
            view.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
            view.level = .floating
            let content = NSView()
            content.wantsLayer = true
            content.layer?.cornerRadius = 13
            content.layer?.borderWidth = 2
            content.layer?.borderColor = NSColor(Ink.mark).withAlphaComponent(0.95).cgColor
            content.layer?.backgroundColor = NSColor(Ink.mark).withAlphaComponent(0.18).cgColor
            view.contentView = content
            panel = view
        }
        panel?.setFrame(Display.accessibilityRect(rect, primaryTop: top), display: true)
        panel?.orderFrontRegardless()
    }
}
