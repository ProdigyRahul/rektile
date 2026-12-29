import SwiftUI

/// What the pointer can change about the workspace and the selected window.
struct Inspector: View {
    let controller: Controller

    private var model: Engine { controller.engine }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if model.policy.manual { snapping } else { spacing }
                window
            }
            .padding(.trailing, 1)
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        .toggleStyle(SmallSwitch())
    }

    private var spacing: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Spacing").sectionTitle()
                Spacer()
                SymbolButton(symbol: "arrow.counterclockwise", title: "Reset spacing", size: 22) {
                    controller.beginChange()
                    controller.perform("gap 10")
                    controller.perform("margin 12")
                    controller.perform("ratio 56")
                    controller.endChange()
                }
            }
            .frame(height: 22)
            metric("Gaps", value: model.session.gap, command: "gap", help: "Space between windows")
            metric("Edges", value: model.session.margin, command: "margin", help: "Space at the screen edges")
            if [.tall, .wide, .center].contains(model.arrangement) {
                metric(
                    "Main", value: model.workspace.ratio, command: "ratio", range: 20...80, suffix: "%",
                    help: "Share of the main window")
            } else {
                let aero = controller.aero != nil
                HStack(spacing: 2) {
                    Text("Tile size")
                    Spacer()
                    SymbolButton(symbol: "minus", title: "Shrink selected tile", size: 24) {
                        controller.perform(aero ? "resize smart -50" : "shrink")
                    }
                    SymbolButton(symbol: "plus", title: "Grow selected tile", size: 24) {
                        controller.perform(aero ? "resize smart +50" : "grow")
                    }
                    SymbolButton(symbol: "equal", title: "Make tiles even", size: 24) {
                        controller.perform(aero ? "balance-sizes" : "balance")
                    }
                }
                .frame(height: 24)
                .disabled(model.arrangement == .accordion || model.selected == 0)
            }
        }
    }

    private var snapping: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Snapping").sectionTitle().frame(height: 22)
            row("Snap at edges") {
                Toggle(
                    "Snap at edges",
                    isOn: Binding(
                        get: { controller.input.snapEdges },
                        set: { value in
                            do { try controller.changeSnapping { $0.snapEdges = value } } catch {
                                controller.notify(error.localizedDescription)
                            }
                        })
                ).labelsHidden()
            }
            Button("All placements") { controller.openSettings(.snapping) }
        }
    }

    @ViewBuilder private var window: some View {
        if let tile = model.selectedTile, let label = controller.labels[tile.id] {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ApplicationIcon(label: label, size: 22)
                    Text(label.name).sectionTitle().lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    actions(tile)
                }
                .frame(height: 24)
                row("Workspace") {
                    Picker(
                        "Workspace",
                        selection: Binding(
                            get: { tile.page },
                            set: { page in
                                controller.perform(
                                    "move-node-to-workspace --window-id \(tile.id) -- \(model.key(page))")
                            })
                    ) {
                        ForEach(model.pages, id: \.self) { Text(controller.workspaceTitle($0)).tag($0) }
                    }
                    .popUp().frame(maxWidth: 126)
                }
                if tile.loan.page != 0 {
                    row("From " + controller.workspaceTitle(tile.loan.page)) {
                        Button("Return") { controller.perform("borrow") }
                    }
                }
                row("Size") {
                    Text(verbatim: "\(tile.frame.w) × \(tile.frame.h)").monospacedDigit().foregroundStyle(
                        Ink.muted)
                }
                if model.policy.manual {
                    HStack {
                        Button("Center") { controller.perform("snap center", activate: true) }
                        Button("Restore") { controller.perform("snap restore", activate: true) }
                            .disabled(tile.snap.page == 0)
                    }
                } else {
                    option("Float", tile.floating, "float")
                    option("Zoom", model.workspace.zoomed != 0, "zoom")
                    if !tile.floating { tabs(tile) }
                }
                if model.policy.dwindle {
                    Button(tile.state.layer == 3 ? "Leave scratchpad" : "To scratchpad") {
                        controller.perform("scratchpad move", activate: true)
                    }
                }
            }
        } else {
            Text("No window selected").foregroundStyle(Ink.muted)
        }
    }

    @ViewBuilder private func tabs(_ tile: Tile) -> some View {
        let others = model.visibleTiles.filter { $0.id != tile.id && !$0.floating }
        if !model.groupMembers.isEmpty {
            row("Tabs") { Button("Leave group") { controller.perform("group leave") } }
        } else if !others.isEmpty {
            row("Tabs") {
                Menu("Group with") {
                    ForEach(others, id: \.id) { other in
                        Button(controller.labels[other.id]?.name ?? "Window") {
                            controller.perform("group with \(other.id)")
                        }
                    }
                }
                .popUp().fixedSize()
            }
        }
    }

    private func actions(_ tile: Tile) -> some View {
        Menu {
            Button("Focus window") { controller.perform("raise \(tile.id)", activate: true) }
            Button("Move to next display") {
                controller.perform(
                    model.policy.manual ? "snap next-display" : "send next-screen", activate: true)
            }
            .disabled(model.screens.count <= 1)
            WindowDestinations(controller: controller, id: tile.id)
            Divider()
            Button("Grid overlay…") { controller.perform("grid-overlay") }
            Button("Next window of this app") { controller.perform("focus app-next", activate: true) }
            Button("Previous window of this app") { controller.perform("focus app-prev", activate: true) }
        } label: {
            Image(systemName: "ellipsis").frame(width: 24, height: 22).contentShape(Rectangle())
        }
        .tint(Ink.muted).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("Window actions")
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            control()
        }
        .frame(height: 24)
    }

    private func option(_ title: String, _ on: Bool, _ action: String) -> some View {
        row(title) {
            Toggle(title, isOn: Binding(get: { on }, set: { _ in controller.perform(action) })).labelsHidden()
        }
    }

    private func metric(
        _ title: String, value: Int64, command: String, range: ClosedRange<Double> = 0...64,
        suffix: String = " pt", help: String
    ) -> some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 42, alignment: .leading)
            Slider(
                value: Binding(
                    get: { Double(value) },
                    set: { controller.perform("\(command) \(Int($0.rounded()))") }
                ),
                in: range,
                onEditingChanged: { editing in
                    if editing { controller.beginChange() } else { controller.endChange() }
                }
            )
            .controlSize(.small).tint(Ink.mark)
            .accessibilityLabel(help).accessibilityValue("\(value)\(suffix)")
            Text("\(value)\(suffix)").monospacedDigit().foregroundStyle(Ink.muted)
                .frame(width: 38, alignment: .trailing)
        }
        .frame(height: 24).help(help)
    }
}
