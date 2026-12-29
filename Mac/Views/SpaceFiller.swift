import AppKit
import RektileBlood
import SwiftUI

extension Controller {
    /// The space that the snapped windows leave free, and the windows that
    /// could take it. The last used one comes first.
    var openSpace: (frame: CGRect, windows: [UInt64])? {
        guard input.keymap.manual, let selected = engine.selectedTile, selected.snap.page != 0 else {
            return nil
        }
        let others = engine.visibleTiles.filter { $0.snap.page == 0 && $0.id != selected.id }
            .sorted { $0.recency > $1.recency }.map(\.id)
        var plan = engine
        guard let first = others.first, (try? plan.execute("snap fill --window-id \(first)")) != nil,
            let tile = plan.tiles.first(where: { $0.id == first })
        else { return nil }
        return (tile.frame.rect, others)
    }

    /// Only a key, a menu or a drag may lead here. A script or a link that
    /// places several windows must not have the keyboard taken away.
    func suggestWindows(after action: String = "snap ") {
        guard action.hasPrefix("snap ") else { return }
        suggesting?.cancel()
        guard input.suggestsWindows == true, isLive, let code = engine.selectedTile?.snap.code,
            action.hasPrefix("snap fill") || rt_snap_shares(code), openSpace != nil
        else { return }
        // The snap raises its window, which would take the keyboard again.
        let (placement, current) = (writeTask, revision)
        suggesting = Task { [weak self] in
            await placement?.value
            guard let self, !Task.isCancelled, self.revision == current else { return }
            self.onOpenSpace?()
        }
    }
}

struct SpaceFiller: View {
    let model: RecentWindowsModel
    let choose: (Int?) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        ZStack {
            shape.fill(Ink.surface.opacity(0.94)).overlay(shape.strokeBorder(Ink.mark, lineWidth: 2))
                .onTapGesture { choose(nil) }
            RecentWindows(model: model, plain: true) { choose($0) }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Fill the free space")
    }
}

/// Covers the free space with the windows that could take it. Escape, a click
/// beside them or turning to another window leaves everything as it is.
@MainActor
final class SpaceFillerPanel: TransientPanel {
    let model: RecentWindowsModel
    private weak var controller: Controller?

    init?(controller: Controller) {
        guard let (area, windows) = controller.openSpace else { return nil }
        model = RecentWindowsModel(controller, windows: windows, in: area.size)
        self.controller = controller
        super.init(title: "Fill the free space", size: area.size)
        contentView = NSHostingView(rootView: SpaceFiller(model: model) { [weak self] in self?.choose($0) })
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        setFrame(Display.accessibilityRect(area, primaryTop: top), display: false)
    }

    func present() { makeKeyAndOrderFront(nil) }

    override func handle(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 36, 76, 49: choose(model.selection)
        case 53: orderOut(nil)
        default: return model.move(with: event)
        }
        return true
    }

    private func choose(_ index: Int?) {
        let item = index.flatMap { model.items.indices.contains($0) ? model.items[$0] : nil }
        orderOut(nil)
        guard let item, let controller, controller.perform("raise \(item.id)", activate: true) else { return }
        controller.perform("snap fill --window-id \(item.id)", activate: true)
    }
}
