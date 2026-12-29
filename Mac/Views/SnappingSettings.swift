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
