import AppKit
import RaktileBlood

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
        guard let page = current.screens.first(where: { $0.id == display })?.page, page != 0,
            ordinal > 0, ordinal <= catalog.count,
            current.tiles.contains(where: { $0.id == id && !$0.sleeping })
        else { throw EngineError.unavailable }
        var next = current
        let action = catalog[Int(ordinal - 1)].command.dropFirst("snap ".count)
        try next.execute("place-frame \(action) --window-id \(id) --screen-id \(display)")
        if next.selected != id { try next.execute("raise \(id)") }
        return next
    }
}

@MainActor
final class EdgeSnapping {
    private let footprint = WindowFootprint()
    private var task: Task<Void, Never>?
    private(set) var target: EdgeTarget?

    func begin(_ controller: Controller) {
        guard task == nil, controller.desktop.controlsPointer, controller.input.snapEdges, controller.isLive
        else {
            return
        }
        target = nil
        task = Task { [weak self, weak controller] in
            while !Task.isCancelled, NSEvent.pressedMouseButtons & 1 != 0 {
                guard let self, let controller, controller.isLive, controller.input.snapEdges else { break }
                self.update(controller)
                try? await Task.sleep(for: .milliseconds(20))
            }
            if !Task.isCancelled {
                self?.footprint.hide()
                self?.task = nil
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        footprint.hide()
        target = nil
    }

    private func update(_ controller: Controller) {
        guard let point = CGEvent(source: nil)?.location else { return }
        let next = EdgeTarget.at(point, displays: controller.displays, prior: target)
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

    func hide() { panel?.orderOut(nil) }

    func show(_ rect: CGRect) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        if panel == nil {
            let view = NSPanel(
                contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false)
            view.isReleasedWhenClosed = false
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
            content.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.95).cgColor
            content.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
            view.contentView = content
            panel = view
        }
        panel?.setFrame(Display.accessibilityRect(rect, primaryTop: top), display: true)
        panel?.orderFrontRegardless()
    }
}
