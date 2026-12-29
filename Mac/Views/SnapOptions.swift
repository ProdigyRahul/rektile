import SwiftUI

/// Everything about snapping that is set once, in groups by what the user
/// is doing at that moment.
struct SnapOptionsView: View {
    let controller: Controller
    @State var draft: SnapPreferences
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Snapping options").pageTitle()
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 20) {
                    dragging
                    neighbors
                    repeating
                }
                VStack(spacing: 20) {
                    sizes
                    tiling
                    system
                }
            }
            .toggleStyle(.switch).controlSize(.small).tint(Ink.mark).monospacedDigit()
            if let problem { Text(problem).foregroundStyle(Ink.accent) }
            HStack {
                Button("Reset shortcuts") { draft.bindings[controller.input.snapPreset] = [] }
                    .disabled((draft.bindings[controller.input.snapPreset] ?? []).isEmpty)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    do {
                        try controller.changeSnapping { $0.snap = draft }
                        dismiss()
                    } catch { problem = error.localizedDescription }
                }.buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 760)
        .background(Ink.surface).foregroundStyle(Ink.text).font(.system(size: 13))
        .onChange(of: draft) { _, _ in problem = nil }
    }

    private var dragging: some View {
        SettingsGroup(title: "While dragging") {
            SettingRow(title: "Drop zones with ⇧") {
                Picker("Drop zones with Shift", selection: $draft.zones) {
                    Text("Off").tag(String?.none)
                    ForEach(DropZone.sets, id: \.name) { Text($0.title).tag(String?.some($0.name)) }
                    if !controller.savedPlans.isEmpty {
                        Divider()
                        ForEach(controller.savedPlans) { Text($0.name).tag(String?.some($0.id.uuidString)) }
                    }
                }.popUp().fixedSize()
            }
            .help("Hold ⇧ while you drag a window to see the zones, and drop it into one.")
        }
    }

    private var neighbors: some View {
        SettingsGroup(title: "Windows side by side") {
            option("Resize together", flag(\.linked))
                .help(
                    "Drag the border between snapped windows, or repeat a shortcut, and the others make room.")
            Divided {
                option("Bring forward together", flag(\.together))
                    .help("Using one snapped window also shows the ones beside it.")
            }
        }
    }

    private var repeating: some View {
        SettingsGroup(title: "Repeated shortcuts") {
            option("Cycle through sizes", Binding(get: { !draft.once }, set: { draft.once = !$0 }))
            Divided {
                option("Move halves to the next display", flag(\.crossDisplay)).disabled(draft.once)
            }
            Divided { option("Cycle only stacked windows of similar size", flag(\.sameSizeStack)) }
        }
    }

    private var sizes: some View {
        SettingsGroup(title: "Sizes") {
            stepper("Almost maximize", "\(draft.percent)%", $draft.percent, 1...100)
            Divided { stepper("Larger and smaller by", "\(draft.step) pt", $draft.step, 1...1000) }
            Divided {
                SettingRow(title: "Specified size") {
                    HStack(spacing: 6) {
                        TextField("Width", value: $draft.width, format: .number.grouping(.never))
                            .frame(width: 52)
                        Text("×").foregroundStyle(Ink.muted)
                        TextField("Height", value: $draft.height, format: .number.grouping(.never))
                            .frame(width: 52)
                        Text("pt").foregroundStyle(Ink.muted).fixedSize()
                    }
                    .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                }
            }
            if controller.input.keymap.manual {
                let edge = Binding(get: { draft.screenGap ?? draft.gap }, set: { draft.screenGap = $0 })
                Divided { stepper("Gap at the screen edges", "\(edge.wrappedValue) pt", edge, 0...64) }
                Divided { stepper("Gap between windows", "\(draft.gap) pt", $draft.gap, 0...64) }
            }
        }
    }

    private var tiling: some View {
        let row = Binding(get: { draft.rowLimit ?? 3 }, set: { draft.rowLimit = $0 })
        let column = Binding(get: { draft.columnLimit ?? 3 }, set: { draft.columnLimit = $0 })
        return SettingsGroup(title: "Tile all windows") {
            stepper("Windows per row", "\(row.wrappedValue)", row, 1...16)
            Divided { stepper("Windows per column", "\(column.wrappedValue)", column, 1...16) }
        }
    }

    private var system: some View {
        SettingsGroup(title: "macOS and other apps") {
            SettingRow(title: "Space for Stage Manager") {
                Picker(
                    "Space for Stage Manager",
                    selection: Binding(get: { draft.stageInset ?? 0 }, set: { draft.stageInset = $0 })
                ) {
                    Text("None").tag(Int16(0))
                    Text("72 pt on the left").tag(Int16(72))
                    Text("72 pt on the right").tag(Int16(-72))
                }.popUp().fixedSize()
            }
            Divided {
                option("Let links place windows", flag(\.allowLinks))
                    .help("Other apps can then place windows and apply your saved layouts with a link.")
            }
        }
    }

    private func flag(_ field: WritableKeyPath<SnapPreferences, Bool?>) -> Binding<Bool> {
        Binding(get: { draft[keyPath: field] == true }, set: { draft[keyPath: field] = $0 })
    }

    private func option(_ title: String, _ enabled: Binding<Bool>) -> some View {
        SettingRow(title: title) { Toggle(title, isOn: enabled).labelsHidden() }
    }

    private func stepper<Value: Strideable>(
        _ title: String, _ shown: String, _ value: Binding<Value>, _ range: ClosedRange<Value>
    ) -> some View {
        SettingRow(title: title) {
            Text(shown).foregroundStyle(Ink.muted)
            Stepper(title, value: value, in: range).labelsHidden()
        }
    }
}
