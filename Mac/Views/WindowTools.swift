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
        ToolBar {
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
        return ToolButton(title: title, selected: selected, hint: hint) {
            controller.perform(command, activate: true)
        } glyph: {
            if command == "scrolling off" {
                LayoutGlyph(layout: .split).frame(width: 27)
            } else {
                Image(systemName: symbol).font(.system(size: 16, weight: .medium))
            }
        }
        .disabled(!enabled)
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
