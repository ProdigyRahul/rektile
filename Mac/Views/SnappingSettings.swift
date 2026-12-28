import RaktileBlood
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 22) {
                Toggle("Snap at screen edges", isOn: toggle(\.snapEdges))
                    .help("Drag a window to a side, corner or edge and release to place it.")
                if controller.input.keymap.manual {
                    Text(controller.input.keymap.title + " shortcuts").foregroundStyle(Ink.muted)
                } else {
                    Toggle("Add Rectangle shortcuts", isOn: toggle(\.rectangle))
                        .help("Keep your keymap and add the available Rectangle shortcuts.")
                }
                Spacer()
                Button("Options…") { editing = true }
            }
            .toggleStyle(.switch).controlSize(.small)
            if !controller.snapLayer.skipped.isEmpty {
                let skipped = controller.snapLayer.skipped
                Label(
                    "\(skipped.count) shortcuts kept by \(controller.input.keymap.title)",
                    systemImage: "exclamationmark.circle"
                )
                .foregroundStyle(Ink.muted).help(skipped.joined(separator: ", "))
            }
            Hairline()
            let items = controller.snapLayer.items.filter { $0.matches(search) }
            ShortcutGroups(controller: controller, matches: items)
        }
        .sheet(isPresented: $editing) {
            SnapOptionsView(controller: controller, draft: controller.input.snapping)
        }
    }
}

private struct SnapOptionsView: View {
    let controller: Controller
    @State var draft: SnapPreferences
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Snapping options").font(.system(size: 18, weight: .semibold))
            Toggle(
                "Cycle sizes on repeated presses",
                isOn: Binding(
                    get: { !draft.once }, set: { draft.once = !$0 }))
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
                if controller.input.keymap.manual {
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
        }.padding(24).frame(width: 408)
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
