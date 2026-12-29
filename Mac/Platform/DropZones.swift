import AppKit
import RektileBlood
import SwiftUI

/// A place for a window that is dragged while ⇧ is held.
struct DropZone: Equatable {
    let display: UInt64
    /// What `place-frame` does with the window.
    let action: String
    let frame: CGRect

    /// Sets that need no saved layout.
    static let sets: [(name: String, title: String, actions: [String])] = [
        ("thirds", "Three columns", ["first-third", "center-third", "last-third"]),
        ("center", "Wide center", ["first-fourth", "center-half", "last-fourth"]),
        ("quarters", "Quarters", ["top-left", "top-right", "bottom-left", "bottom-right"]),
    ]

    static func under(_ point: CGPoint, in zones: [DropZone]) -> DropZone? {
        guard point.x.isFinite, point.y.isFinite, abs(point.x) < 2_000_000, abs(point.y) < 2_000_000
        else { return nil }
        let frames = zones.map { Frame($0.frame) }
        let index = rt_zone_at(frames, frames.count, Int64(floor(point.x)), Int64(floor(point.y)))
        guard blood_last_trap_code() == 0, index > 0, index <= zones.count else { return nil }
        return zones[Int(index) - 1]
    }
}

extension Controller {
    /// The engine decides where each zone is, as it does for the drop.
    func dropZones(on display: UInt64) -> [DropZone] {
        guard let choice = input.snapping.zones else { return [] }
        var actions = DropZone.sets.first { $0.name == choice }?.actions ?? []
        if let plan = savedPlans.first(where: { $0.id.uuidString == choice }) {
            let position = engine.screensFromLeft.firstIndex { $0.id == display }
            var entries = plan.targets.filter { $0.display == position }
            // A layout for one display works on every other one too.
            if entries.isEmpty { entries = plan.targets.filter { $0.display == plan.targets[0].display } }
            actions = entries.map { "custom " + $0.placement.arguments }
        }
        var zones: [DropZone] = []
        for action in actions {
            guard let next = try? engine.placing(engine.selected, by: action, on: display),
                let frame = next.selectedTile?.frame.rect, !zones.contains(where: { $0.frame == frame })
            else { continue }
            zones.append(DropZone(display: display, action: action, frame: frame))
        }
        return zones
    }
}

/// Draws the zones of one display. Clicks go through it.
@MainActor
final class ZoneOverlay {
    private var panel: NSPanel?
    private var shown: (zones: [DropZone], marked: DropZone?)?
    private let alpha: CGFloat
    var frames: [CGRect] { panel?.contentView?.layer?.sublayers?.map(\.frame) ?? [] }
    var isVisible: Bool { panel?.isVisible == true }

    init(alpha: CGFloat = 1) { self.alpha = alpha }

    func hide() {
        guard shown != nil else { return }
        shown = nil
        // Its layers are as large as the display, so do not keep them.
        panel?.orderOut(nil)
        panel = nil
    }

    func show(_ zones: [DropZone], marked: DropZone?, on display: Display) {
        guard !zones.isEmpty, let top = NSScreen.screens.first?.frame.maxY else { return hide() }
        if let shown, shown.zones == zones, shown.marked == marked { return }
        let panel = panel ?? makePanel()
        self.panel = panel
        if shown?.zones != zones {
            panel.setFrame(Display.accessibilityRect(display.usable, primaryTop: top), display: true)
            panel.contentView?.layer?.sublayers = zones.map { zone in
                let layer = CALayer()
                // Layers count from the bottom.
                layer.frame = CGRect(
                    x: zone.frame.minX - display.usable.minX, y: display.usable.maxY - zone.frame.maxY,
                    width: zone.frame.width, height: zone.frame.height
                ).insetBy(dx: 4, dy: 4)
                (layer.cornerRadius, layer.cornerCurve, layer.borderWidth) = (13, .continuous, 2)
                return layer
            }
        }
        shown = (zones, marked)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (zone, layer) in zip(zones, panel.contentView?.layer?.sublayers ?? []) {
            let color = zone == marked ? NSColor(Ink.mark) : NSColor(white: 0.5, alpha: 1)
            layer.borderColor = color.withAlphaComponent(0.95).cgColor
            layer.backgroundColor = color.withAlphaComponent(zone == marked ? 0.3 : 0.18).cgColor
        }
        CATransaction.commit()
        panel.orderFrontRegardless()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Drop zones"
        panel.isReleasedWhenClosed = false
        panel.alphaValue = alpha
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]
        panel.level = .floating
        let content = NSView()
        content.wantsLayer = true
        panel.contentView = content
        return panel
    }
}
