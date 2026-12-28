import SwiftUI
import UniformTypeIdentifiers

struct WorkspaceMap: View {
    let controller: Controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var target: UInt64?

    private var model: Engine { controller.engine }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let tiles = model.visibleTiles
            let area = model.currentScreen?.area.rect ?? PreviewDesktop.display.usable
            let overlap =
                model.effective == .accordion || model.workspace.zoomed != 0 || tiles.contains { $0.floating }
            let foreground = tiles.firstIndex { $0.id == model.selected } ?? 0
            ZStack(alignment: .topLeading) {
                Wallpaper()
                if tiles.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "macwindow.badge.plus").font(.system(size: 27))
                        Text(
                            controller.isPreview
                                ? "Add a preview window"
                                : (controller.isLive ? "Open a window here" : "Tiling paused")
                        )
                        .font(.system(size: 14, weight: .medium))
                        if controller.isPreview {
                            Button("Add window") { controller.changePreviewCount(1) }
                                .buttonStyle(PrimaryButton())
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(width: size.width, height: size.height)
                    .background(.black.opacity(0.32))
                }
                ForEach(tiles, id: \.id) { tile in
                    let frame = mapFrame(tile.frame.rect, area: area, size: size)
                    let selected = tile.id == model.selected
                    MapTile(
                        label: controller.labels[tile.id], size: frame.size, selected: selected,
                        floating: tile.floating, isTarget: target == tile.id,
                        zoomed: model.workspace.zoomed == tile.id
                    )
                    .frame(width: frame.width, height: frame.height)
                    .background {
                        if overlap {
                            Wallpaper().frame(width: size.width, height: size.height)
                                .offset(
                                    x: (size.width - frame.width) / 2 - frame.minX,
                                    y: (size.height - frame.height) / 2 - frame.minY
                                )
                                .frame(width: frame.width, height: frame.height)
                                .clipShape(
                                    RoundedRectangle(
                                        cornerRadius: min(11, min(frame.width, frame.height) * 0.14),
                                        style: .continuous))
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        controller.perform("raise \(tile.id)", activate: true)
                    }
                    .onTapGesture { controller.perform("raise \(tile.id)") }
                    .draggable(String(tile.id)) {
                        ApplicationIcon(label: controller.labels[tile.id], size: 52)
                    }
                    .dropDestination(for: String.self) { values, _ in
                        guard let text = values.first, let source = UInt64(text), source != tile.id else {
                            return false
                        }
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
                        Button(model.workspace.zoomed == tile.id ? "Restore size" : "Zoom window") {
                            controller.perform("raise \(tile.id)")
                            controller.perform("zoom")
                        }
                        WindowDestinations(controller: controller, id: tile.id)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(controller.labels[tile.id]?.name ?? "Window")
                    .accessibilityAddTraits(selected ? [.isSelected, .isButton] : [.isButton])
                    .accessibilityAction { controller.perform("raise \(tile.id)") }
                    .help("Click to select, double-click to focus, or drag to swap")
                    .offset(x: frame.minX, y: frame.minY)
                    .zIndex(
                        selected
                            ? 2000
                            : (tile.floating
                                ? 1200
                                : 1050 - Double(abs((tiles.firstIndex { $0.id == tile.id } ?? 0) - foreground)))
                    )
                }
                if !overlap && tiles.count > 1 && (model.effective == .tall || model.effective == .wide) {
                    let first = mapFrame(tiles[0].frame.rect, area: area, size: size)
                    let next = mapFrame(tiles[1].frame.rect, area: area, size: size)
                    let across = model.effective == .tall
                    MapDivider(controller: controller, area: area.size, size: size, across: across)
                        .position(
                            x: across ? (first.maxX + next.minX) / 2 : size.width / 2,
                            y: across ? size.height / 2 : (first.maxY + next.minY) / 2
                        )
                        .zIndex(2100)
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: "workspace-map")
            .animation(
                reduceMotion || controller.changingValue ? nil : .snappy(duration: 0.25),
                value: tiles.map { $0.frame.rect }
            )
            .animation(
                reduceMotion || controller.changingValue ? nil : .snappy(duration: 0.25), value: tiles.map(\.id)
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(
                .black.opacity(0.06), lineWidth: 0.5))
    }

    private func mapFrame(_ rect: CGRect, area: CGRect, size: CGSize) -> CGRect {
        let sx = size.width / max(1, area.width)
        let sy = size.height / max(1, area.height)
        return CGRect(
            x: (rect.minX - area.minX) * sx, y: (rect.minY - area.minY) * sy,
            width: max(1, rect.width * sx), height: max(1, rect.height * sy))
    }
}

private struct MapTile: View {
    let label: WindowLabel?
    let size: CGSize
    let selected: Bool
    let floating: Bool
    let isTarget: Bool
    let zoomed: Bool
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque

    private var tint: Color { scheme == .light ? .white : Color(white: 0.085) }

    var body: some View {
        let small = min(size.width, size.height)
        let radius = min(11, small * 0.14)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let icon = max(12, min(52, small * 0.34))
        ZStack {
            shape.fill(tint.opacity(opaque ? 1 : (selected ? 0.76 : (hovered ? 0.69 : 0.56))))
            if small >= 24 {
                VStack(spacing: 6) {
                    ApplicationIcon(label: label, size: icon)
                    if size.height >= 88 && size.width >= 76 {
                        Text(label?.name ?? "Window")
                            .font(.system(size: 13, weight: selected ? .semibold : .medium))
                            .foregroundStyle(Ink.text)
                            .lineLimit(1).padding(.horizontal, 8)
                    }
                }
            }
            if size.width >= 95 && size.height >= 100 {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle().fill(Ink.text.opacity(0.18)).frame(width: 5, height: 5)
                    }
                    Spacer()
                    if floating || zoomed {
                        Image(systemName: floating ? "square.on.square" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.muted)
                    }
                }
                .padding(12)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .overlay(
            shape.strokeBorder(
                selected || isTarget ? Ink.mark : .white.opacity(0.5),
                lineWidth: selected || isTarget ? 1.6 : 0.6)
        )
        .clipShape(shape)
        .onHover { hovered = $0 }
    }
}

private struct MapDivider: View {
    let controller: Controller
    let area: CGSize
    let size: CGSize
    let across: Bool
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
                DragGesture(minimumDistance: 1, coordinateSpace: .named("workspace-map"))
                    .onChanged { value in
                        if !dragging {
                            controller.beginChange()
                            dragging = true
                        }
                        let unit =
                            across
                            ? value.location.x / max(1, size.width) : value.location.y / max(1, size.height)
                        let point = min(1, max(0, unit)) * (across ? area.width : area.height)
                        controller.perform("divider \(Int(point.rounded()))")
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
