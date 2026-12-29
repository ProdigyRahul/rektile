import AppKit
import Observation
import SwiftUI

/// The windows of every workspace, the last used one first.
@MainActor @Observable
final class RecentWindowsModel {
    struct Item: Identifiable, Equatable {
        let id: UInt64
        let label: WindowLabel?
        let desk: OverviewModel.Desk
    }

    static let limit = 28
    static let cell = CGSize(width: 112, height: 120)
    let items: [Item]
    let columns: Int
    var selection = 0

    /// Suggestions for a space of this size.
    init(_ controller: Controller, windows: [UInt64], in size: CGSize) {
        let fitting = max(1, Int((size.width - 24) / Self.cell.width))
        let rows = max(1, Int((size.height - 24) / Self.cell.height))
        let desk = OverviewModel(controller).desks.first { $0.id == controller.engine.page }
        items = windows.prefix(min(Self.limit, fitting * rows)).compactMap { id in
            desk.map { Item(id: id, label: controller.labels[id], desk: $0) }
        }
        columns = min(max(items.count, 1), fitting, 7)
    }

    /// The windows of other workspaces only, if one of them is to come here.
    init(_ controller: Controller, elsewhere: Bool = false) {
        let engine = controller.engine
        let desks = Dictionary(
            OverviewModel(controller).desks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let shown = engine.tiles.enumerated().filter { _, tile in
            !tile.sleeping && (!elsewhere || (tile.page != engine.page && tile.state.layer == 0))
        }
        let recent = shown.sorted { a, b in
            if a.element.id == engine.selected || b.element.id == engine.selected {
                return a.element.id == engine.selected && b.element.id != engine.selected
            }
            return (b.element.recency, a.offset) < (a.element.recency, b.offset)
        }
        items = recent.prefix(Self.limit).compactMap { _, tile in
            desks[tile.page].map { Item(id: tile.id, label: controller.labels[tile.id], desk: $0) }
        }
        columns = min(max(items.count, 1), 7)
        // The first one is the window in use, so start with the one before.
        if items.count > 1, items[0].id == engine.selected { selection = 1 }
    }

    func move(_ step: Int) {
        guard !items.isEmpty else { return }
        selection = ((selection + step) % items.count + items.count) % items.count
    }

    func moveRow(_ step: Int) {
        let next = selection + step * columns
        if items.indices.contains(next) { selection = next }
    }

    /// Returns whether this is one of the keys that move the selection.
    func move(with event: NSEvent) -> Bool {
        switch event.keyCode {
        case 48: move(event.modifierFlags.contains(.shift) ? -1 : 1)
        case 123: move(-1)
        case 124: move(1)
        case 125: moveRow(1)
        case 126: moveRow(-1)
        default: return false
        }
        return true
    }
}

struct RecentWindows: View {
    let model: RecentWindowsModel
    /// All windows are on the same workspace, on a background of its own.
    var plain = false
    let choose: (Int) -> Void

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(108), spacing: 4), count: model.columns), spacing: 4
        ) {
            ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                card(item, selected: index == model.selection)
                    .contentShape(Rectangle()).onTapGesture { choose(index) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        plain
                            ? item.label?.name ?? "Window"
                            : "\(item.label?.name ?? "Window"), \(item.desk.title)"
                    )
                    .accessibilityAddTraits(index == model.selection ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { choose(index) }
            }
        }
        .padding(14)
        .foregroundStyle(Ink.text)
        .background(plain ? .clear : Ink.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .fixedSize()
    }

    private func card(_ item: RecentWindowsModel.Item, selected: Bool) -> some View {
        VStack(spacing: 7) {
            ApplicationIcon(label: item.label, size: 54)
            VStack(spacing: 5) {
                Text(item.label?.name ?? "Window").font(.system(size: 12.5, weight: .medium))
                if !plain
                    || model.items.contains(where: { $0.id != item.id && $0.label?.pid == item.label?.pid })
                {
                    HStack(spacing: 5) {
                        PlaceGlyph(desk: item.desk, window: item.id)
                        if !plain {
                            Text(item.desk.named ? item.desk.title : item.desk.key)
                                .font(.system(size: 11)).foregroundStyle(Ink.muted)
                        }
                    }
                }
            }
            .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .frame(width: 108, height: 116)
        .background(
            selected ? Ink.selected : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Where a window stands on its workspace. It tells two windows of one app
/// apart without reading their titles.
struct PlaceGlyph: View {
    let desk: OverviewModel.Desk
    let window: UInt64

    var body: some View {
        Canvas { context, size in
            let (sx, sy) = (size.width / max(1, desk.area.width), size.height / max(1, desk.area.height))
            let own = desk.windows.first { $0.id == window || $0.tabs.contains { $0.id == window } }?.id
            for item in desk.windows.sorted(by: { a, _ in a.id != own }) {
                let frame = CGRect(
                    x: (item.frame.minX - desk.area.minX) * sx, y: (item.frame.minY - desk.area.minY) * sy,
                    width: item.frame.width * sx, height: item.frame.height * sy
                ).insetBy(dx: 0.5, dy: 0.5)
                context.fill(
                    Path(roundedRect: frame, cornerRadius: 1.5),
                    with: .color(item.id == own ? Ink.mark : Ink.muted.opacity(0.35)))
            }
        }
        .frame(width: 24, height: 15).accessibilityHidden(true)
    }
}

/// Stays open while the modifiers of its shortcut are down, and goes to the
/// chosen window when they come up. Opened without a shortcut, it waits for
/// Return or a click.
@MainActor
final class RecentWindowsPanel: TransientPanel {
    let model: RecentWindowsModel
    private weak var controller: Controller?
    /// Brings the chosen window here instead of going to it.
    let borrows: Bool
    private let modifiers: NSEvent.ModifierFlags
    private let pressed: () -> NSEvent.ModifierFlags
    private var watching: Task<Void, Never>?

    init(
        controller: Controller, modifiers: NSEvent.ModifierFlags, borrows: Bool = false,
        pressed: @escaping () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags }
    ) {
        model = RecentWindowsModel(controller, elsewhere: borrows)
        self.borrows = borrows
        self.controller = controller
        // Shift goes backwards, so letting go of it chooses nothing.
        let held = modifiers.subtracting(.shift)
        self.modifiers = held.isEmpty ? modifiers : held
        self.pressed = pressed
        super.init(title: borrows ? "Borrow a window" : "Recent windows", size: CGSize(width: 600, height: 150))
        hasShadow = true
        let view = NSHostingView(rootView: RecentWindows(model: model) { [weak self] in self?.choose($0) })
        contentView = view
        setContentSize(view.fittingSize)
    }

    private var released: Bool { !modifiers.isEmpty && pressed().isDisjoint(with: modifiers) }

    func present() {
        // A quick tap goes straight to the last window.
        guard !model.items.isEmpty, !released else { return choose(model.selection) }
        if let area = controller?.currentScreen?.visibleFrame {
            setFrameOrigin(
                CGPoint(
                    x: (area.midX - frame.width / 2).rounded(), y: (area.midY - frame.height / 2).rounded()))
        }
        makeKeyAndOrderFront(nil)
        guard !modifiers.isEmpty else { return }
        // The release can come before this panel receives the keyboard.
        watching = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(40))
                guard let self, self.isVisible else { return }
                if self.released { return self.choose(self.model.selection) }
            }
        }
    }

    func advance() { model.move(1) }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .flagsChanged, !modifiers.isEmpty, event.modifierFlags.isDisjoint(with: modifiers) {
            return choose(model.selection)
        }
        // The modifiers of the shortcut are still down.
        if event.type == .keyDown, handle(event) { return }
        super.sendEvent(event)
    }

    override func handle(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 36, 76, 49: choose(model.selection)
        case 53: orderOut(nil)
        default: return model.move(with: event)
        }
        return true
    }

    override func orderOut(_ sender: Any?) {
        watching?.cancel()
        super.orderOut(sender)
    }

    private func choose(_ index: Int) {
        let item = model.items.indices.contains(index) ? model.items[index] : nil
        orderOut(nil)
        if let item { controller?.perform("\(borrows ? "borrow" : "raise") \(item.id)", activate: true) }
    }
}
