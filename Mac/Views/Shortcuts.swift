import SwiftUI

struct ShortcutList: View {
    let controller: Controller
    let search: String
    @State private var selectedMode = "main"

    private var matches: [Shortcut] {
        controller.shortcuts.filter { item in
            search.isEmpty ? item.mode == selectedMode : item.matches(search)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Keymap").foregroundStyle(Ink.muted)
                Picker(
                    "Keymap",
                    selection: Binding(
                        get: { controller.input.keymap },
                        set: { source in
                            do {
                                try controller.selectProfile(source)
                                selectedMode = "main"
                            } catch { controller.notify(error.localizedDescription) }
                        })
                ) {
                    ForEach(Keymap.allCases) { source in Text(source.title).tag(source) }
                }
                .labelsHidden().fixedSize()
                Spacer()
                if let profile = controller.aero {
                    if search.isEmpty {
                        let modes = Picker("Mode", selection: $selectedMode) {
                            ForEach(profile.modes, id: \.self) { name in
                                Text(name.capitalized).tag(name)
                            }
                        }.labelsHidden()
                        ViewThatFits(in: .horizontal) {
                            modes.pickerStyle(.segmented).fixedSize()
                            modes.pickerStyle(.menu).frame(maxWidth: 180)
                        }
                    }
                    if controller.input.keymap == .personal {
                        SymbolButton(symbol: "arrow.clockwise", title: "Reload AeroSpace config") {
                            controller.perform("reload-config")
                            selectedMode = "main"
                        }
                    }
                } else if controller.input.keymap.manual {
                    Text("New windows keep their size and position.").foregroundStyle(Ink.muted)
                } else {
                    Text("Modifiers").foregroundStyle(Ink.muted)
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
                    if !controller.config.bindings.isEmpty {
                        Button("Restore defaults") {
                            do { try controller.editSettings { $0.bindings = [] } } catch {
                                controller.notify(error.localizedDescription)
                            }
                        }
                    }
                }
            }
            if controller.input.keymap == .omarchy {
                Toggle(
                    "Hold ⌃⌘ to drag, right-drag to resize, or scroll through workspaces",
                    isOn: Binding(
                        get: { controller.input.gestures != false },
                        set: { enabled in
                            do { try controller.changeSnapping { $0.gestures = enabled } } catch {
                                controller.notify(error.localizedDescription)
                            }
                        })
                ).toggleStyle(.switch).controlSize(.small).onAppear { controller.refreshAccess() }
                if controller.accessScope == .chosenApps {
                    Label(
                        "Mouse gestures need Override System Protections. They don’t work with Choose Apps.",
                        systemImage: "exclamationmark.circle"
                    ).foregroundStyle(Ink.muted)
                }
            }
            if let message = controller.aero?.warnings.first {
                Label(message, systemImage: "exclamationmark.circle").foregroundStyle(Ink.muted).lineLimit(1)
            }
            if !controller.conflicts.isEmpty {
                Label("In use by another app or macOS", systemImage: "exclamationmark.circle")
                    .foregroundStyle(Ink.accent)
            }
            if let secure = controller.secureInput {
                HStack {
                    Label(
                        "Secure Input is on. Letters, digits and symbols need ⌃ or ⌘ to work as shortcuts.",
                        systemImage: "exclamationmark.circle"
                    )
                    .foregroundStyle(Ink.accent)
                    .help("Apps turn it on to keep a password private. It ends when they let go.")
                    .layoutPriority(1)
                    Spacer()
                    if let app = secure.app { Text("macOS reports \(app)").foregroundStyle(Ink.muted) }
                }.lineLimit(1)
            }
            Hairline()
            ShortcutGroups(controller: controller, matches: matches)
        }
        .onAppear { controller.checkSecureInput() }
        .onChange(of: controller.input.keymap) { _, _ in selectedMode = "main" }
        .onDisappear { if controller.recording != nil { controller.record(nil) } }
    }
}

extension Shortcut {
    func matches(_ query: String) -> Bool {
        query.isEmpty || title.localizedStandardContains(query) || keys.localizedStandardContains(query)
            || sequence.joined(separator: " ").localizedStandardContains(query)
            || group.localizedStandardContains(query) || mode.localizedStandardContains(query)
            || Chord.labels(keys).joined().localizedStandardContains(query)
    }
}

struct ShortcutGroups: View {
    let controller: Controller
    let matches: [Shortcut]

    var body: some View {
        if matches.isEmpty {
            Text("No matching shortcuts").foregroundStyle(Ink.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let grouped = Dictionary(grouping: matches, by: \.group)
            let unique = NSOrderedSet(array: matches.map(\.group)).array.compactMap { $0 as? String }
            let groups = unique.contains("Saved") ? ["Saved"] + unique.filter { $0 != "Saved" } : unique
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(groups, id: \.self) { group in
                        Text(group).sectionTitle().frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                        ForEach(grouped[group] ?? []) { binding in
                            ShortcutRow(controller: controller, binding: binding)
                        }
                        Spacer().frame(height: 14)
                    }
                }
                .padding(.trailing, 8)
            }
        }
    }
}

private struct ShortcutRow: View {
    let controller: Controller
    let binding: Shortcut
    @State private var hovered = false
    @State private var removing = false
    private var saved: WindowPlan? { controller.savedPlans.first { $0.command == binding.command } }
    private var snap: Bool {
        controller.snapLayer.items.contains(binding) && !controller.primaryShortcuts.contains(binding)
    }
    private var isRecording: Bool { controller.recording == binding.command }

    var body: some View {
        HStack(spacing: 8) {
            if snap {
                Button {
                    if controller.perform(binding.command, activate: true), controller.isPreview {
                        controller.section = .workspace
                    }
                } label: {
                    HStack(spacing: 12) {
                        PlacementGlyph(command: binding.command)
                        Text(binding.title)
                    }
                }.buttonStyle(.plain).help(
                    controller.isPreview ? "Try in preview" : "Apply to the selected window")
                if controller.snapLayer.skipped.contains(binding.title) {
                    Text("In use by keymap").font(.system(size: 11)).foregroundStyle(Ink.muted)
                }
            } else {
                Text(binding.title)
            }
            if controller.conflicts.contains(binding.title) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Ink.accent)
                    .help("This shortcut is in use. Click the keys to change it.")
            }
            Spacer()
            if controller.aero != nil && !snap {
                if binding.mode != "main" {
                    Text(binding.mode.capitalized).font(.system(size: 12)).foregroundStyle(Ink.muted)
                }
                Keycaps(keys: binding.keys).help(binding.sequence.joined(separator: " → "))
            } else if isRecording {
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
                            Text(hovered ? "Add shortcut" : "Unassigned").foregroundStyle(Ink.muted)
                        } else {
                            Keycaps(keys: binding.keys)
                        }
                    }
                    .frame(minWidth: 94, minHeight: 28, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Record a new shortcut").accessibilityLabel("Change \(binding.title)")
                .accessibilityValue(binding.keys)
                Menu {
                    if let saved {
                        Button("Edit…") { controller.editingPlan = saved }
                        Button("Duplicate…") { controller.editingPlan = saved.copy() }
                        Button("Delete…", role: .destructive) { removing = true }
                        Divider()
                    } else if let spec = PlacementSpec.duplicate(binding.command) {
                        Button("Duplicate as custom placement…") {
                            controller.editingPlan = WindowPlan(
                                name: binding.title + " copy",
                                targets: [PlanEntry(placement: spec)])
                        }
                        Divider()
                    }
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
        .alert("Delete “\(binding.title)”?", isPresented: $removing) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                guard let saved else { return }
                do { try controller.removePlan(saved) } catch { controller.notify(error.localizedDescription) }
            }
        } message: {
            Text("This also removes the shortcuts assigned to it.")
        }
    }

    private func save(_ keys: String?) {
        do {
            if snap {
                try controller.assignSnap(binding, keys: keys)
                return
            }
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
