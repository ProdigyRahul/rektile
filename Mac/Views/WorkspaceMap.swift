import SwiftUI
import UniformTypeIdentifiers

extension Engine {
    func visibleTiles(on page: UInt64) -> [Tile] {
        tiles.filter { $0.page == page && !$0.sleeping && !$0.state.concealed }
    }

    fileprivate func desk(_ page: UInt64) -> Workspace {
        page > 0 && page <= desks.count ? desks[Int(page) - 1] : Self.emptyDesk()
    }
}

/// Every display in miniature, where it stands on the desk.
struct WorkspaceMap: View {
    let controller: Controller

    var body: some View {
        let places = controller.engine.screens.map { screen in
            (screen, controller.displays.first { $0.id == screen.id }?.bounds ?? screen.area.rect)
        }
        let whole = places.reduce(CGRect.null) { $0.union($1.1) }
        GeometryReader { proxy in
            if !whole.isEmpty {
                let scale = min(proxy.size.width / whole.width, proxy.size.height / whole.height)
                let left = (proxy.size.width - whole.width * scale) / 2
                let top = (proxy.size.height - whole.height * scale) / 2
                ForEach(places, id: \.0.id) { screen, bounds in
                    // Displays that touch each other still need a line between them.
                    let gap: CGFloat = places.count > 1 ? 3 : 0
                    let size = CGSize(
                        width: bounds.width * scale - 2 * gap, height: bounds.height * scale - 2 * gap)
                    DisplayMap(
                        controller: controller, screen: screen, bounds: bounds, size: size,
                        named: places.count > 1
                    )
                    .frame(width: size.width, height: size.height)
                    .offset(
                        x: left + (bounds.minX - whole.minX) * scale + gap,
                        y: top + (bounds.minY - whole.minY) * scale + gap)
                }
            }
        }
    }
}

private struct DisplayMap: View {
    let controller: Controller
    let screen: WorkArea
    let bounds: CGRect
    let size: CGSize
    let named: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var target: UInt64?
    @State private var receiving = false

    private var model: Engine { controller.engine }
    private var current: Bool { model.page == screen.page }

    var body: some View {
        let tiles = model.visibleTiles(on: screen.page)
        let groups = model.tabGroups(on: screen.page)
        let desk = model.desk(screen.page)
        let effective = Arrangement(rawValue: desk.effective) ?? .tall
        let overlap = effective == .accordion || desk.zoomed != 0 || tiles.contains { $0.floating }
        let foreground = tiles.firstIndex { $0.id == desk.focused } ?? 0
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack(alignment: .topLeading) {
            Wallpaper()
            if tiles.isEmpty { empty }
            ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                let bar = groups.first { $0.front == tile.id && $0.bar.height > 0 }?.bar
                let depth = depth(of: tile, desk: desk, distance: abs(index - foreground))
                tileView(tile, bar: bar, desk: desk).zIndex(depth)
                if let group = groups.first(where: { $0.front == tile.id }) {
                    strip(group).zIndex(depth + 0.5)
                }
            }
            if !overlap && tiles.count > 1 && [.tall, .wide, .center].contains(effective) {
                divider(tiles[0].frame.rect, tiles[1].frame.rect, across: effective != .wide)
            }
            if named {
                Text(controller.workspaceTitle(screen.page)).font(.system(size: 11, weight: .medium))
                    .lineLimit(1).foregroundStyle(.white)
                    .padding(.horizontal, 8).frame(height: 20)
                    .background(current ? Ink.mark : .black.opacity(0.55), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(8).allowsHitTesting(false).zIndex(3000)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: screen.id)
        .animation(
            reduceMotion || controller.changingValue ? nil : .snappy(duration: 0.25),
            value: tiles.map { $0.frame.rect }
        )
        .animation(
            reduceMotion || controller.changingValue ? nil : .snappy(duration: 0.25), value: tiles.map(\.id)
        )
        .clipShape(shape)
        .overlay(shape.strokeBorder(.black.opacity(0.10), lineWidth: 0.5))
        .overlay(shape.strokeBorder(Ink.mark, lineWidth: receiving ? 2 : 0))
        .contentShape(shape)
        .onTapGesture { if !current { controller.selectWorkspace(screen.page) } }
        .dropDestination(for: String.self) { values, _ in
            guard let text = values.first, let source = UInt64(text),
                model.tiles.first(where: { $0.id == source })?.page != screen.page
            else { return false }
            return controller.perform("place \(source) -- \(model.key(screen.page))")
        } isTargeted: {
            receiving = $0 && named
        }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "macwindow.badge.plus").font(.system(size: 24))
            Text(
                controller.isPreview
                    ? "No windows here yet" : (controller.isLive ? "Open a window here" : "Tiling paused")
            )
            .font(.system(size: 13, weight: .medium))
            if controller.isPreview {
                Button("Add window") { controller.changePreviewCount(1) }.buttonStyle(PrimaryButton())
            }
        }
        .foregroundStyle(.white)
        .frame(width: size.width, height: size.height)
        .background(.black.opacity(0.32))
    }

    private func divider(_ first: CGRect, _ next: CGRect, across: Bool) -> some View {
        let (first, next) = (map(first), map(next))
        return MapDivider(size: size, across: across, space: screen.id, controller: controller) { point in
            // The engine counts from the edge of the area for windows.
            across
                ? bounds.minX + point.x * bounds.width / size.width - screen.area.rect.minX
                : bounds.minY + point.y * bounds.height / size.height - screen.area.rect.minY
        }
        .disabled(!current)
        .position(
            x: across ? (first.maxX + next.minX) / 2 : size.width / 2,
            y: across ? size.height / 2 : (first.maxY + next.minY) / 2
        )
        .zIndex(2100)
    }

    private func depth(of tile: Tile, desk: Workspace, distance: Int) -> Double {
        tile.id == desk.focused ? 2000 : (tile.floating ? 1200 : 1050 - Double(distance))
    }

    /// The tabs lie on their own tile, below any window that floats over it.
    @ViewBuilder private func strip(_ group: Engine.TabGroup) -> some View {
        let bar = map(group.bar)
        if group.bar.height > 0 && bar.width >= 60 {
            TabStrip(tabs: TabStrip.Tab.all(in: group, labels: controller.labels), inset: 0) {
                controller.perform("raise \($0)")
            } release: {
                controller.perform("group leave --window-id \($0)")
            }
            .frame(width: bar.width - 10, height: 24)
            .offset(x: bar.minX + 5, y: bar.minY + 5)
        }
    }

    /// A group's tile includes the bar with its tabs.
    private func tileView(_ tile: Tile, bar: CGRect?, desk: Workspace) -> some View {
        let frame = map(bar.map(tile.frame.rect.union) ?? tile.frame.rect)
        let selected = tile.id == model.selected
        return MapTile(
            label: controller.labels[tile.id], frame: frame, canvas: size, selected: selected,
            floating: tile.floating, isTarget: target == tile.id, zoomed: desk.zoomed == tile.id,
            tabbed: bar != nil, origin: tile.loan.page == 0 ? nil : model.key(tile.loan.page)
        )
        .frame(width: frame.width, height: frame.height)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { controller.perform("raise \(tile.id)", activate: true) }
        .onTapGesture { controller.perform("raise \(tile.id)") }
        .draggable(String(tile.id)) { ApplicationIcon(label: controller.labels[tile.id], size: 52) }
        .dropDestination(for: String.self) { values, _ in
            guard let text = values.first, let source = UInt64(text), source != tile.id else { return false }
            return controller.perform("swap \(source) \(tile.id)")
        } isTargeted: { highlighted in
            if highlighted { target = tile.id } else if target == tile.id { target = nil }
        }
        .contextMenu {
            Button("Focus window") { controller.perform("raise \(tile.id)", activate: true) }
            Button(tile.floating ? "Tile window" : "Float window") {
                controller.perform("raise \(tile.id)")
                controller.perform("float")
            }
            Button(desk.zoomed == tile.id ? "Restore size" : "Zoom window") {
                controller.perform("raise \(tile.id)")
                controller.perform("zoom")
            }
            if tile.loan.page != 0 {
                Button("Return to \(controller.workspaceTitle(tile.loan.page))") {
                    controller.perform("borrow --window-id \(tile.id)")
                }
            }
            WindowDestinations(controller: controller, id: tile.id)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(controller.labels[tile.id]?.name ?? "Window")
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : [.isButton])
        .accessibilityAction { controller.perform("raise \(tile.id)") }
        .help("Click to select, double-click to focus, or drag to swap")
        .offset(x: frame.minX, y: frame.minY)
    }

    private func map(_ rect: CGRect) -> CGRect {
        let sx = size.width / max(1, bounds.width)
        let sy = size.height / max(1, bounds.height)
        return CGRect(
            x: (rect.minX - bounds.minX) * sx, y: (rect.minY - bounds.minY) * sy,
            width: max(1, rect.width * sx), height: max(1, rect.height * sy))
    }
}

/// A frosted pane: the blurred wallpaper behind it, a tint and the app.
struct MapTile: View {
    let label: WindowLabel?
    let frame: CGRect
    let canvas: CGSize
    let selected: Bool
    let floating: Bool
    let isTarget: Bool
    let zoomed: Bool
    var tabbed = false
    /// Leaves out the app, for a tile that shows its tabs instead.
    var bare = false
    /// The workspace that a borrowed window belongs to.
    var origin: String?
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        let small = min(frame.width, frame.height)
        let shape = RoundedRectangle(cornerRadius: min(8, small * 0.14), style: .continuous)
        let light = scheme == .light
        let strength = opaque ? 1 : (light ? 0.66 : 0.58) + (selected ? 0.12 : (hovered ? 0.06 : 0))
        ZStack {
            Wallpaper(style: .soft).frame(width: canvas.width, height: canvas.height)
                .offset(
                    x: (canvas.width - frame.width) / 2 - frame.minX,
                    y: (canvas.height - frame.height) / 2 - frame.minY
                )
                .frame(width: frame.width, height: frame.height)
            Rectangle().fill((light ? Color.white : Color(white: 0.07)).opacity(strength))
            if small >= 24 && !bare {
                VStack(spacing: 7) {
                    ApplicationIcon(label: label, size: max(12, min(46, small * 0.34)))
                    if frame.height >= 88 && frame.width >= 76 {
                        Text(label?.name ?? "Window")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.text)
                            .lineLimit(1).padding(.horizontal, 8)
                    }
                }
            }
            if frame.width >= 95 && frame.height >= 100 && !tabbed {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle().fill(Ink.text.opacity(0.2)).frame(width: 5, height: 5)
                    }
                    Spacer()
                    if let origin {
                        Text("from \(origin)").font(.system(size: 11)).foregroundStyle(Ink.muted).lineLimit(1)
                    }
                    if floating || zoomed {
                        Image(systemName: floating ? "square.on.square" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(Ink.muted)
                    }
                }
                .padding(10)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                selected || isTarget ? Ink.mark : .white.opacity(light ? 0.55 : 0.14),
                lineWidth: selected || isTarget ? 2 : 0.5)
        )
        .onHover { hovered = $0 }
    }
}

private struct MapDivider: View {
    let size: CGSize
    let across: Bool
    let space: UInt64
    let controller: Controller
    let position: (CGPoint) -> CGFloat
    @State private var hovered = false
    @State private var dragging = false

    var body: some View {
        Capsule()
            .fill(.white)
            .frame(width: across ? 4 : 30, height: across ? 30 : 4)
            .shadow(color: .black.opacity(0.4), radius: 1.5, y: 0.5)
            .opacity(hovered || dragging ? 1 : 0)
            .frame(width: across ? 12 : size.width, height: across ? size.height : 12)
            .contentShape(Rectangle())
            .onHover { entered in
                hovered = entered
                if entered {
                    (across ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set()
                } else {
                    NSCursor.arrow.set()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(space))
                    .onChanged { value in
                        if !dragging {
                            controller.beginChange()
                            dragging = true
                        }
                        let point = CGPoint(
                            x: min(size.width, max(0, value.location.x)),
                            y: min(size.height, max(0, value.location.y)))
                        controller.perform("divider \(max(0, Int(position(point).rounded())))")
                    }
                    .onEnded { _ in finish() }
            )
            .onTapGesture(count: 2) { controller.perform("ratio 50") }
            .onDisappear {
                finish()
                if hovered { NSCursor.arrow.set() }
            }
            .help("Drag to resize the main pane, or double-click for equal halves")
            .accessibilityHidden(true)
    }

    private func finish() {
        if dragging { controller.endChange() }
        dragging = false
    }
}

struct WindowDestinations: View {
    let controller: Controller
    let id: UInt64

    var body: some View {
        Divider()
        destinations("Send window", "move-node-to-workspace")
        destinations("Move and follow", "move-node-to-workspace --focus-follows-window")
        destinations("Move all app windows", "move-app-to-workspace")
        destinations("Move app and follow", "move-app-to-workspace --focus-follows-window")
        if controller.engine.screens.count > 1 {
            Menu("Move to display") {
                ForEach(controller.engine.screens, id: \.id) { screen in
                    let name = controller.displays.first { $0.id == screen.id }?.name ?? "Display"
                    Button(name) {
                        controller.perform(
                            "move-node-to-workspace --window-id \(id) -- \(controller.engine.key(screen.page))")
                    }
                    .disabled(screen.page == controller.engine.page)
                }
            }
        }
    }

    private func destinations(_ title: String, _ command: String) -> some View {
        Menu(title) {
            ForEach(controller.engine.pages, id: \.self) { page in
                Button(controller.workspaceTitle(page)) {
                    controller.perform("\(command) --window-id \(id) -- \(controller.engine.key(page))")
                }.disabled(page == controller.engine.page && !command.hasPrefix("move-app-to-workspace"))
            }
        }
    }
}
