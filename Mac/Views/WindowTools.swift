import SwiftUI

extension Engine {
    var groupMembers: [Tile] {
        guard let selectedTile, selectedTile.parent != 0,
            groups.contains(where: { $0.id == selectedTile.parent && $0.style == 8 })
        else { return [] }
        return tiles.filter { $0.parent == selectedTile.parent && !$0.floating && !$0.sleeping }
    }

    var scratch: [Tile] { tiles.filter { $0.state.layer >= 2 && !$0.sleeping } }
    var overlayShown: Bool { scratch.contains { $0.state.layer == 3 } }
}

struct WindowTools: View {
    let controller: Controller
    private var engine: Engine { controller.engine }

    var body: some View {
        let tile = engine.selectedTile
        let selected = tile != nil
        let tiled = tile?.floating == false
        let grouped = !engine.groupMembers.isEmpty
        HStack(spacing: 8) {
            if controller.input.keymap.manual {
                tool("Left half", "rectangle.lefthalf.filled", "snap left-half", enabled: selected)
                tool("Right half", "rectangle.righthalf.filled", "snap right-half", enabled: selected)
                tool("Top half", "rectangle.tophalf.filled", "snap top-half", enabled: selected)
                tool("Bottom half", "rectangle.bottomhalf.filled", "snap bottom-half", enabled: selected)
                tool("Maximize", "arrow.up.left.and.arrow.down.right", "snap maximize", enabled: selected)
                tool("Tile all", "square.grid.2x2", "snap tile-all", enabled: selected)
                tool(
                    "Restore all", "arrow.counterclockwise", "snap restore-all",
                    enabled: engine.visibleTiles.contains(where: { $0.snap.page != 0 }))
            } else {
                tool("Dwindle", "rectangle.split.3x1", "scrolling off", selected: !engine.workspace.scrolling)
                tool("Scroll", "rectangle.split.3x1.fill", "scrolling on", selected: engine.workspace.scrolling)
                tool(
                    "Rotate", "rotate.right", "layout horizontal vertical",
                    enabled: tiled && !engine.workspace.scrolling)
                tool(
                    grouped ? "Ungroup" : "Group", "square.stack", "group toggle", selected: grouped,
                    enabled: tiled)
                tool("Pin", "pin", "pin", selected: tile?.state.layer == 1, enabled: selected)
                tool(
                    "Natural size", "rectangle.inset.filled", "pseudo", selected: tile?.state.pseudo == true,
                    enabled: tiled)
                tool(
                    "Scratchpad", "rectangle.on.rectangle", "scratchpad toggle", selected: engine.overlayShown,
                    enabled: !engine.scratch.isEmpty)
            }
        }
    }

    private func tool(
        _ title: String, _ symbol: String, _ command: String, selected: Bool = false, enabled: Bool = true
    ) -> some View {
        let keys = controller.currentShortcuts.first { $0.command == command }?.keys ?? "off"
        let hint = keys == "off" ? title : title + "  " + Chord.labels(keys).joined()
        return Button {
            controller.perform(command, activate: true)
        } label: {
            VStack(spacing: 9) {
                Group {
                    if command == "scrolling off" {
                        LayoutGlyph(layout: .split).frame(width: 31, height: 21)
                    } else {
                        Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                    }
                }.frame(height: 24).foregroundStyle(selected ? Ink.mark : Ink.muted)
                Text(title).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.86)
                    .foregroundStyle(selected ? Ink.accent : Ink.text)
            }.frame(maxWidth: .infinity).frame(height: 78)
        }
        .buttonStyle(WindowToolStyle(selected: selected))
        .disabled(!enabled).accessibilityAddTraits(selected ? .isSelected : []).help(hint)
    }
}

private struct WindowToolStyle: ButtonStyle {
    let selected: Bool
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                selected ? Ink.selectedLayout : (configuration.isPressed ? Ink.selected : Ink.input),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .opacity(enabled ? 1 : 0.55)
            .contentShape(Rectangle())
    }
}

struct GroupNavigator: View {
    let controller: Controller

    var body: some View {
        let members = controller.engine.groupMembers
        if !members.isEmpty {
            HStack(spacing: 2) {
                ForEach(members.prefix(4), id: \.id) { item in
                    let active = controller.engine.selected == item.id
                    let name = controller.labels[item.id]?.name ?? "Window"
                    Button {
                        controller.perform("raise \(item.id)", activate: true)
                    } label: {
                        ApplicationIcon(label: controller.labels[item.id], size: 17).frame(
                            width: 26, height: 24)
                    }.buttonStyle(QuietButton(selected: active)).help(name)
                        .accessibilityLabel("Select " + name).accessibilityAddTraits(active ? .isSelected : [])
                }
                if members.count > 4 {
                    Menu("+\(members.count - 4)") {
                        ForEach(members.dropFirst(4), id: \.id) { item in
                            Button(controller.labels[item.id]?.name ?? "Window") {
                                controller.perform("raise \(item.id)", activate: true)
                            }
                        }
                    }.menuStyle(.borderlessButton).fixedSize()
                }
            }
        }
    }
}

struct ManualInspector: View {
    let controller: Controller

    var body: some View {
        let tile = controller.engine.selectedTile
        VStack(alignment: .leading, spacing: 16) {
            Text("Placement").sectionTitle()
            if let tile, let label = controller.labels[tile.id] {
                HStack(spacing: 8) {
                    ApplicationIcon(label: label, size: 24)
                    Text(label.name).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Menu {
                        WindowDestinations(controller: controller, id: tile.id)
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 22)
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(
                        "Move window")
                }
                Text("\(tile.frame.w) × \(tile.frame.h) pt")
                    .monospacedDigit().foregroundStyle(Ink.muted)
                HStack {
                    Button("Center") { controller.perform("snap center", activate: true) }
                    Button("Restore") { controller.perform("snap restore", activate: true) }
                        .disabled(tile.snap.page == 0)
                }
                if controller.engine.screens.count > 1 {
                    Button("Move to next display") { controller.perform("snap next-display", activate: true) }
                }
            } else {
                Text("No window selected").foregroundStyle(Ink.muted)
            }
            Hairline()
            Toggle(
                "Snap at edges",
                isOn: Binding(
                    get: { controller.input.snapEdges },
                    set: { value in
                        do { try controller.changeSnapping { $0.snapEdges = value } } catch {
                            controller.notify(error.localizedDescription)
                        }
                    })
            ).toggleStyle(.switch).controlSize(.small)
            Button("All placement actions…") { controller.openSettings(.snapping) }
            Spacer(minLength: 0)
        }
    }
}
