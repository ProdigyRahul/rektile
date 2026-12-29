import AppKit
import Observation
import SwiftUI

/// All workspaces as they would look, with the apps in them. It needs no
/// screen recording: the engine lays out the hidden ones on a copy.
@MainActor @Observable
final class OverviewModel {
    struct Desk: Identifiable, Equatable {
        let id: UInt64
        let key: String
        let title: String
        let area: CGRect
        let windows: [Window]
        let focused: UInt64
        var named: Bool { title != "Workspace \(key)" }
    }
    struct Window: Identifiable, Equatable {
        let id: UInt64
        let frame: CGRect
        let label: WindowLabel?
        let floating: Bool
        /// The windows that share this tile, this one included.
        var tabs: [TabStrip.Tab] = []
    }

    private(set) var desks: [Desk] = []
    /// Empty workspaces without a name of their own.
    private(set) var spare: [Desk] = []
    var selection: UInt64
    @ObservationIgnored private var typed = ""
    @ObservationIgnored private weak var controller: Controller?

    init(_ controller: Controller) {
        self.controller = controller
        selection = controller.engine.page
        refresh()
    }

    func refresh() {
        guard let controller else { return }
        let engine = controller.engine
        let all = engine.pages.map { page -> Desk in
            var shown = engine
            if !engine.visiblePages.contains(page) { try? shown.execute("workspace -- " + engine.key(page)) }
            return Desk(page, in: shown, of: controller)
        }
        desks = all.filter { !$0.windows.isEmpty || $0.named || engine.visiblePages.contains($0.id) }
        spare = all.filter { desk in !desks.contains { $0.id == desk.id } }
    }

    var columns: Int { desks.count <= 4 ? min(2, desks.count) : (desks.count <= 9 ? 3 : 4) }

    /// The spare workspaces are one row below the pictures.
    func move(dx: Int, dy: Int) {
        let order = desks + spare
        guard let index = order.firstIndex(where: { $0.id == selection }) else { return }
        var next = index + dx
        if dy < 0 {
            next = index < desks.count ? index - columns : desks.count - 1
        } else if dy > 0 {
            guard index < desks.count else { return }
            let lastRow = index / columns == (desks.count - 1) / columns
            next = lastRow ? desks.count : min(index + columns, desks.count - 1)
        }
        if order.indices.contains(next) { selection = order[next].id }
    }

    /// Returns the workspace as soon as no other key can follow.
    func type(_ character: String) -> UInt64? {
        let keys = (desks + spare).map { ($0.key.lowercased(), $0.id) }
        let text = character.lowercased()
        typed = keys.contains { $0.0.hasPrefix(typed + text) } ? typed + text : text
        guard let match = keys.first(where: { $0.0 == typed }) else { return nil }
        selection = match.1
        return keys.contains { $0.0 != typed && $0.0.hasPrefix(typed) } ? nil : match.1
    }

    func release(_ window: UInt64) {
        controller?.perform("group leave --window-id \(window)")
        refresh()
    }

    func place(_ dropped: [String], on desk: Desk) -> Bool {
        guard let controller, let text = dropped.first, let id = UInt64(text),
            controller.perform("place \(id) -- \(desk.key)")
        else { return false }
        refresh()
        return true
    }
}

extension OverviewModel.Desk {
    /// A workspace that is visible in `engine`.
    @MainActor init(_ page: UInt64, in engine: Engine, of controller: Controller) {
        let screen = engine.screens.first { $0.page == page }
        let groups = engine.tabGroups(on: page)
        let windows = engine.visibleTiles(on: page).map { tile -> OverviewModel.Window in
            let group = groups.first { $0.front == tile.id }
            return OverviewModel.Window(
                id: tile.id, frame: group.map { tile.frame.rect.union($0.bar) } ?? tile.frame.rect,
                label: controller.labels[tile.id], floating: tile.floating,
                tabs: group.map { TabStrip.Tab.all(in: $0, labels: controller.labels) } ?? [])
        }
        self.init(
            id: page, key: engine.key(page), title: controller.workspaceTitle(page),
            area: screen?.area.rect ?? PreviewDesktop.display.usable, windows: windows,
            focused: engine.desks[Int(page) - 1].focused)
    }

    /// Where a frame lies on a picture of this size.
    func map(_ rect: CGRect, to size: CGSize) -> CGRect {
        let (sx, sy) = (size.width / max(1, area.width), size.height / max(1, area.height))
        return CGRect(
            x: (rect.minX - area.minX) * sx, y: (rect.minY - area.minY) * sy,
            width: max(1, rect.width * sx), height: max(1, rect.height * sy))
    }
}

struct Overview: View {
    let model: OverviewModel
    /// Shows a workspace, and one of its windows if there is an identifier.
    let choose: (OverviewModel.Desk, UInt64?) -> Void

    static let width: CGFloat = 268

    var body: some View {
        VStack(spacing: 18) {
            ScrollView {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(Self.width), spacing: 18), count: max(1, model.columns)),
                    spacing: 16
                ) {
                    ForEach(model.desks) { desk in
                        DeskCard(model: model, desk: desk, choose: choose)
                    }
                }
                .padding(4)
            }
            .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            if !model.spare.isEmpty {
                HStack(spacing: 4) {
                    ForEach(model.spare) { SpareChip(model: model, desk: $0, choose: choose) }
                }
            }
        }
        .padding(18)
        .font(.system(size: 13)).foregroundStyle(Ink.text)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct DeskCard: View {
    let model: OverviewModel
    let desk: OverviewModel.Desk
    let choose: (OverviewModel.Desk, UInt64?) -> Void
    @State private var targeted = false

    var body: some View {
        let ratio = min(2.4, max(0.8, desk.area.width / max(1, desk.area.height)))
        let size = CGSize(width: Overview.width, height: min(190, Overview.width / ratio))
        let selected = model.selection == desk.id
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topLeading) {
                Wallpaper(style: .soft)
                ForEach(desk.windows) { window in
                    let frame = desk.map(window.frame, to: size)
                    MapTile(
                        label: window.label, frame: frame, canvas: size, selected: false,
                        floating: window.floating, isTarget: false, zoomed: false,
                        tabbed: window.tabs.count > 1, bare: window.tabs.count > 1
                    )
                    .frame(width: frame.width, height: frame.height)
                    .contentShape(Rectangle())
                    .onTapGesture { choose(desk, window.id) }
                    .draggable(String(window.id)) { ApplicationIcon(label: window.label, size: 44) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(window.label?.name ?? "Window").accessibilityAddTraits(.isButton)
                    .accessibilityAction { choose(desk, window.id) }
                    .offset(x: frame.minX, y: frame.minY)
                    .zIndex(window.id == desk.focused ? 2 : (window.floating ? 1 : 0))
                    if window.tabs.count > 1 {
                        TabStrip(tabs: window.tabs, inset: 0, named: false) {
                            choose(desk, $0)
                        } release: {
                            model.release($0)
                        }
                        .frame(width: min(frame.width - 8, CGFloat(window.tabs.count) * 36), height: 30)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY).zIndex(3)
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                // The ring follows the corners of the picture at a distance.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected || targeted ? Ink.mark : .clear, lineWidth: 2).padding(-4)
            }
            HStack(spacing: 7) {
                Text(desk.title).fontWeight(selected ? .semibold : .regular).lineLimit(1)
                Spacer()
                if desk.named { Keycaps(keys: desk.key) }
            }
            .frame(height: 20).padding(.horizontal, 2)
        }
        .contentShape(Rectangle())
        .onTapGesture { choose(desk, nil) }
        .dropDestination(for: String.self) { values, _ in
            model.place(values, on: desk)
        } isTargeted: {
            targeted = $0
        }
        .accessibilityElement(children: .contain).accessibilityLabel(desk.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction { choose(desk, nil) }
    }
}

private struct SpareChip: View {
    let model: OverviewModel
    let desk: OverviewModel.Desk
    let choose: (OverviewModel.Desk, UInt64?) -> Void
    @State private var targeted = false

    var body: some View {
        Button {
            choose(desk, nil)
        } label: {
            Text(desk.key).font(.system(size: 13, weight: .medium)).monospacedDigit()
                .foregroundStyle(model.selection == desk.id ? Ink.text : Ink.muted)
                .frame(width: 32, height: 30)
        }
        .buttonStyle(QuietButton(selected: model.selection == desk.id || targeted, radius: 8))
        .accessibilityLabel(desk.title + ", empty").help(desk.title)
        .dropDestination(for: String.self) { values, _ in
            model.place(values, on: desk)
        } isTargeted: {
            targeted = $0
        }
    }
}

@MainActor
final class OverviewPanel: TransientPanel {
    private let model: OverviewModel
    private weak var controller: Controller?

    init(controller: Controller) {
        model = OverviewModel(controller)
        self.controller = controller
        super.init(title: "All workspaces", size: CGSize(width: 600, height: 400))
        hasShadow = true
        let view = NSHostingView(
            rootView: Overview(model: model) { [weak self] in self?.choose($0, window: $1) })
        contentView = view
        setContentSize(view.fittingSize)
    }

    func present() {
        if let area = controller?.currentScreen?.visibleFrame {
            let size = CGSize(
                width: min(frame.width, area.width * 0.94), height: min(frame.height, area.height * 0.88))
            setFrame(
                CGRect(
                    x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
                    width: size.width, height: size.height), display: true)
        }
        makeKeyAndOrderFront(nil)
    }

    override func handle(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 123: model.move(dx: -1, dy: 0)
        case 124: model.move(dx: 1, dy: 0)
        case 125: model.move(dx: 0, dy: 1)
        case 126: model.move(dx: 0, dy: -1)
        case 48: model.move(dx: event.modifierFlags.contains(.shift) ? -1 : 1, dy: 0)
        case 36, 76, 49:
            if let desk = desk(model.selection) { choose(desk, window: nil) }
        case 53: orderOut(nil)
        default:
            guard let text = event.charactersIgnoringModifiers, !text.isEmpty else { return false }
            if let page = model.type(text), let desk = desk(page) { choose(desk, window: nil) }
        }
        return true
    }

    private func desk(_ page: UInt64) -> OverviewModel.Desk? {
        (model.desks + model.spare).first { $0.id == page }
    }

    private func choose(_ desk: OverviewModel.Desk, window: UInt64?) {
        orderOut(nil)
        controller?.perform(window.map { "raise \($0)" } ?? "workspace -- \(desk.key)", activate: true)
    }
}
