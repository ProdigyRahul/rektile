import SwiftUI

struct Inspector: View {
    let controller: Controller
    let compact: Bool

    private var model: Engine { controller.engine }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 16) {
            HStack {
                Text("Spacing").sectionTitle()
                Spacer()
                Button("Reset") {
                    controller.beginChange()
                    controller.perform("gap 10")
                    controller.perform("margin 12")
                    controller.perform("ratio 56")
                    controller.endChange()
                }
                .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Ink.muted)
                .help("Reset gaps, margins and main pane size")
            }
            metric("Window gap", value: model.session.gap, command: "gap")
            metric("Screen edge", value: model.session.margin, command: "margin")
            if [.tall, .wide].contains(model.arrangement) {
                metric("Main pane", value: model.workspace.ratio, command: "ratio", range: 20...80, suffix: "%")
            } else {
                HStack {
                    Text("Tile size")
                    Spacer()
                    SymbolButton(symbol: "minus", title: "Shrink selected tile") {
                        controller.perform(controller.aero != nil ? "resize smart -50" : "shrink")
                    }
                    SymbolButton(symbol: "plus", title: "Grow selected tile") {
                        controller.perform(controller.aero != nil ? "resize smart +50" : "grow")
                    }
                    SymbolButton(symbol: "equal", title: "Balance tiles") {
                        controller.perform(controller.aero != nil ? "balance-sizes" : "balance")
                    }
                }
                .frame(height: 43)
                .disabled(model.arrangement == .accordion || model.selected == 0)
            }
            Hairline()
            if let tile = model.selectedTile, let label = controller.labels[tile.id] {
                HStack(spacing: 7) {
                    ApplicationIcon(label: label, size: 24)
                    Text(label.name).sectionTitle().lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    Menu {
                        Button("Focus window") { controller.perform("raise \(tile.id)", activate: true) }
                        Button("Move to next display") { controller.perform("send next-screen") }
                            .disabled(model.screens.count <= 1)
                        WindowDestinations(controller: controller, id: tile.id)
                        Divider()
                        Button("Grid overlay…") { controller.perform("grid-overlay") }
                        Button("Next window of this app") {
                            controller.perform("focus app-next", activate: true)
                        }
                        Button("Previous window of this app") {
                            controller.perform("focus app-prev", activate: true)
                        }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 24, height: 22)
                            .contentShape(Rectangle())
                    }
                    .tint(Ink.muted).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Window actions")
                }
                VStack(spacing: 12) {
                    option("Float window", tile.floating, "float")
                    option("Zoom window", model.workspace.zoomed != 0, "zoom")
                }
            } else {
                Text("No window selected").foregroundStyle(Ink.muted)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 13))
        .foregroundStyle(Ink.text)
    }

    private func option(_ label: String, _ on: Bool, _ action: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Toggle(label, isOn: Binding(get: { on }, set: { _ in controller.perform(action) }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
                .tint(Ink.mark)
        }
    }

    private func metric(
        _ title: String, value: Int64, command: String, range: ClosedRange<Double> = 0...64,
        suffix: String = " pt"
    ) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value)\(suffix)").monospacedDigit().foregroundStyle(Ink.muted)
            }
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
            .controlSize(.regular).tint(Ink.mark)
            .accessibilityLabel(title)
            .accessibilityValue("\(value)\(suffix)")
        }
    }
}
