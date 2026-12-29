import RektileBlood
import SwiftUI

struct SnappingSettings: View {
    let controller: Controller
    let search: String
    @State private var editing = false

    private func toggle(_ field: WritableKeyPath<InputProfile, Bool>) -> Binding<Bool> {
        Binding(
            get: { controller.input[keyPath: field] },
            set: { value in
                do { try controller.changeSnapping { $0[keyPath: field] = value } } catch {
                    controller.notify(error.localizedDescription)
                }
            })
    }

    var body: some View {
        ShortcutPage(
            controller: controller,
            matches: controller.snapLayer.items.filter { $0.application == nil && $0.matches(search) }
        ) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Toggle("Snap at screen edges", isOn: toggle(\.snapEdges))
                        .help("Drag a window to a side, corner or edge and release to place it.")
                    if controller.input.keymap.manual {
                        Toggle(
                            "Suggest windows for the rest",
                            isOn: Binding(
                                get: { controller.input.suggestsWindows == true },
                                set: { value in
                                    do { try controller.changeSnapping { $0.suggestsWindows = value } } catch {
                                        controller.notify(error.localizedDescription)
                                    }
                                })
                        ).padding(.leading, 14)
                            .help("After a snap, choose another window for the free space.")
                    } else {
                        Toggle("Add Rectangle shortcuts", isOn: toggle(\.rectangle)).padding(.leading, 14)
                            .help("Keep your keymap and add the available Rectangle shortcuts.")
                    }
                    Spacer()
                    Menu("New") {
                        Button("Custom placement…") { controller.editingPlan = WindowPlan() }
                        Button("Save current layout…") {
                            do { controller.editingPlan = try controller.captureLayout(name: "") } catch {
                                controller.notify(error.localizedDescription)
                            }
                        }
                    }.popUp().fixedSize()
                    Button("Grid…") { controller.perform("grid-overlay") }
                        .disabled(controller.engine.selected == 0)
                    Button("Options…") { editing = true }
                }
                .toggleStyle(.switch).controlSize(.small).tint(Ink.mark)
                .padding(.horizontal, 14).frame(height: 48)
                if !controller.snapLayer.skipped.isEmpty {
                    let skipped = controller.snapLayer.skipped
                    Divided {
                        Label(
                            "\(skipped.count) shortcuts kept by \(controller.input.keymap.title)",
                            systemImage: "exclamationmark.circle"
                        )
                        .foregroundStyle(Ink.muted).help(skipped.joined(separator: ", "))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).frame(height: 38)
                    }
                }
            }
            .card()
        }
        .sheet(isPresented: $editing) {
            SnapOptionsView(controller: controller, draft: controller.input.snapping)
        }
    }
}

struct SnapOptionsView: View {
    let controller: Controller
    @State var draft: SnapPreferences
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Snapping options").font(.system(size: 18, weight: .semibold))
            Toggle(
                "Cycle sizes on repeated presses",
                isOn: Binding(
                    get: { !draft.once }, set: { draft.once = !$0 }))
            Toggle(
                "Allow links to place windows and apply saved layouts",
                isOn: Binding(
                    get: { draft.allowLinks == true }, set: { draft.allowLinks = $0 }))
            Toggle(
                "Move repeated halves to the adjacent display",
                isOn: Binding(
                    get: { draft.crossDisplay == true }, set: { draft.crossDisplay = $0 })
            ).disabled(draft.once)
            Toggle(
                "Only cycle stacked windows of similar size",
                isOn: Binding(
                    get: { draft.sameSizeStack == true }, set: { draft.sameSizeStack = $0 }))
            Toggle(
                "Resize windows beside a snapped one with it",
                isOn: Binding(
                    get: { draft.linked == true }, set: { draft.linked = $0 }))
            Toggle(
                "Bring windows snapped side by side forward together",
                isOn: Binding(
                    get: { draft.together == true }, set: { draft.together = $0 }))
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Almost maximize")
                    Stepper("\(draft.percent)%", value: $draft.percent, in: 1...100)
                }
                GridRow {
                    Text("Resize step")
                    Stepper("\(draft.step) pt", value: $draft.step, in: 1...1000)
                }
                GridRow {
                    Text("Specified size")
                    HStack {
                        TextField("Width", value: $draft.width, format: .number.grouping(.never)).frame(
                            width: 58)
                        Text("×").foregroundStyle(Ink.muted)
                        TextField("Height", value: $draft.height, format: .number.grouping(.never)).frame(
                            width: 58)
                        Text("pt").foregroundStyle(Ink.muted)
                    }
                }
                GridRow {
                    Text("Windows per row")
                    Stepper(
                        "\(draft.rowLimit ?? 3)",
                        value: Binding(
                            get: { draft.rowLimit ?? 3 },
                            set: { draft.rowLimit = $0 }), in: 1...16)
                }
                GridRow {
                    Text("Windows per column")
                    Stepper(
                        "\(draft.columnLimit ?? 3)",
                        value: Binding(
                            get: { draft.columnLimit ?? 3 },
                            set: { draft.columnLimit = $0 }), in: 1...16)
                }
                GridRow {
                    Text("Drop zones with ⇧")
                    Picker("Drop zones with Shift", selection: $draft.zones) {
                        Text("Off").tag(String?.none)
                        ForEach(DropZone.sets, id: \.name) { Text($0.title).tag(String?.some($0.name)) }
                        if !controller.savedPlans.isEmpty {
                            Divider()
                            ForEach(controller.savedPlans) { Text($0.name).tag(String?.some($0.id.uuidString)) }
                        }
                    }.popUp().help("Hold ⇧ while you drag a window to see the zones, and drop it into one.")
                }
                GridRow {
                    Text("Stage Manager")
                    Picker(
                        "Reserve stage space",
                        selection: Binding(
                            get: { draft.stageInset ?? 0 },
                            set: { draft.stageInset = $0 })
                    ) {
                        Text("No extra gap").tag(Int16(0))
                        Text("72 pt on left").tag(Int16(72))
                        Text("72 pt on right").tag(Int16(-72))
                    }.popUp()
                }
                if controller.input.keymap.manual {
                    GridRow {
                        Text("Screen gaps")
                        Stepper(
                            "\(draft.screenGap ?? draft.gap) pt",
                            value: Binding(
                                get: { draft.screenGap ?? draft.gap },
                                set: { draft.screenGap = $0 }), in: 0...64)
                    }
                    GridRow {
                        Text("Window gaps")
                        Stepper("\(draft.gap) pt", value: $draft.gap, in: 0...64)
                    }
                }
            }.monospacedDigit()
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
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 454)
    }
}

struct PlacementGlyph: View {
    let frame: CGRect?
    init(command: String) {
        var rect = Frame()
        let data = Array(command.dropFirst("snap ".count).utf8)
        if rt_snap_glyph(data, data.count, &rect), blood_last_trap_code() == 0 {
            frame = rect.rect
        } else {
            frame = nil
        }
    }
    var body: some View {
        Group {
            if let frame {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 3).strokeBorder(Ink.muted.opacity(0.65), lineWidth: 1)
                    Rectangle().fill(Ink.muted)
                        .frame(width: max(1, frame.width / 6), height: max(1, frame.height / 6))
                        .offset(x: 2 + frame.minX / 6, y: 2 + frame.minY / 6)
                }
            } else {
                Image(systemName: "macwindow.on.rectangle").foregroundStyle(Ink.muted)
            }
        }.frame(width: 24, height: 17.5).accessibilityHidden(true)
    }
}
