import SwiftUI

struct ShortcutList: View {
    let controller: Controller
    let search: String

    private var matches: [Shortcut] {
        controller.settings.shortcuts.filter {
            search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                || $0.keys.localizedCaseInsensitiveContains(search)
                || $0.command.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Default modifiers").foregroundStyle(Ink.muted)
                Picker(
                    "Default modifiers",
                    selection: Binding(
                        get: { controller.config.modifier },
                        set: { value in
                            do { try controller.editSettings { $0.modifier = value } } catch {
                                controller.notify(error.localizedDescription)
                            }
                        })
                ) {
                    Text("⌃ Control  ⌥ Option").tag("ctrl+alt")
                    Text("⌥ Option").tag("alt")
                    Text("⌃ Control  ⌘ Command").tag("ctrl+cmd")
                }
                .labelsHidden().fixedSize()
                Spacer()
                if !controller.config.bindings.isEmpty {
                    Button("Restore defaults") {
                        do { try controller.editSettings { $0.bindings = [] } } catch {
                            controller.notify(error.localizedDescription)
                        }
                    }
                }
            }
            if !controller.conflicts.isEmpty {
                Label("In use by another app or macOS", systemImage: "exclamationmark.circle")
                    .foregroundStyle(Ink.accent)
            }
            Hairline()
            if matches.isEmpty {
                Text("No matching shortcuts").foregroundStyle(Ink.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(["Focus", "Move", "Layout", "Workspaces", "Raktile"], id: \.self) { group in
                            let items = matches.filter { $0.group == group }
                            if !items.isEmpty {
                                Text(group).sectionTitle().frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 10)
                                ForEach(items) { binding in
                                    ShortcutRow(controller: controller, binding: binding)
                                }
                                Spacer().frame(height: 14)
                            }
                        }
                    }
                    .padding(.trailing, 8)
                }
            }
        }
        .onDisappear { if controller.recording != nil { controller.record(nil) } }
    }
}

private struct ShortcutRow: View {
    let controller: Controller
    let binding: Shortcut
    @State private var hovered = false
    private var isRecording: Bool { controller.recording == binding.command }

    var body: some View {
        HStack(spacing: 8) {
            Text(binding.title)
            if controller.conflicts.contains(binding.title) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Ink.accent)
                    .help("This shortcut is in use. Click the keys to change it.")
            }
            Spacer()
            if isRecording {
                Text("Press a shortcut").foregroundStyle(Ink.accent)
                    .background(
                        Recorder { value in
                            if let keys = value { save(keys) }
                            controller.record(nil)
                        })
                SymbolButton(symbol: "xmark", title: "Cancel recording") { controller.record(nil) }
            } else {
                Button {
                    controller.record(binding.command)
                } label: {
                    Group {
                        if binding.keys == "off" {
                            Text("Disabled").foregroundStyle(Ink.muted)
                        } else {
                            Keycaps(keys: binding.keys)
                        }
                    }
                    .frame(minWidth: 94, minHeight: 28, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Record a new shortcut").accessibilityLabel("Change \(binding.title)")
                .accessibilityValue(binding.keys)
                Menu {
                    Button("Record shortcut") { controller.record(binding.command) }
                    Button("Reset to default") { save(nil) }
                    Button("Disable") { save("off") }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 20, height: 26).contentShape(Rectangle())
                }
                .tint(Ink.muted).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .opacity(hovered ? 1 : 0.65)
                .accessibilityLabel("More actions for \(binding.title)")
            }
        }
        .padding(.horizontal, 8).frame(height: 36)
        .background(hovered || isRecording ? Ink.hover : .clear, in: RoundedRectangle(cornerRadius: 7))
        .onHover { hovered = $0 }
    }

    private func save(_ keys: String?) {
        do {
            try controller.editSettings { config in
                config.bindings.removeAll { $0.command == binding.command }
                if let keys { config.bindings.append(.init(command: binding.command, keys: keys)) }
            }
        } catch { controller.notify(error.localizedDescription) }
    }
}

private struct Recorder: NSViewRepresentable {
    var finish: (String?) -> Void
    func makeNSView(context: Context) -> CaptureView {
        let view = CaptureView()
        view.finish = finish
        return view
    }
    func updateNSView(_ view: CaptureView, context: Context) { view.finish = finish }

    final class CaptureView: NSView {
        var finish: ((String?) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { window.makeFirstResponder(self) }
        }
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard window?.firstResponder === self else { return false }
            keyDown(with: event)
            return true
        }
        override func keyDown(with event: NSEvent) {
            guard !event.isARepeat else { return }
            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if event.keyCode == 53 && flags.isEmpty {
                finish?(nil)
                return
            }
            if event.keyCode == 51 && flags.isEmpty {
                finish?("off")
                return
            }
            guard let chord = Chord(keyCode: event.keyCode, flags: flags) else {
                NSSound.beep()
                return
            }
            finish?(chord.name)
        }
    }
}
