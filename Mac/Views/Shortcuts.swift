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
        ShortcutPage(controller: controller, matches: matches) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("Keymap")
                    keymaps
                    Spacer()
                    if let profile = controller.aero {
                        modes(profile)
                    } else if controller.input.keymap.manual {
                        Text("New windows keep their size and position").foregroundStyle(Ink.muted)
                    } else {
                        if !controller.config.bindings.isEmpty {
                            Button("Restore defaults") {
                                do { try controller.editSettings { $0.bindings = [] } } catch {
                                    controller.notify(error.localizedDescription)
                                }
                            }
                        }
                        modifiers
                    }
                }
                .padding(.horizontal, 14).frame(height: 48)
                Divided {
                    SettingRow(title: "Bring an app forward with a key, or open it") {
                        Button("Add app…") {
                            guard let bundle = InstalledApplication.choose(prompt: "Choose") else { return }
                            do { try controller.addAppKey(bundle) } catch {
                                controller.notify(error.localizedDescription)
                            }
                        }
                    }
                    .help("Press the key again to step through the windows of that app")
                }
                Divided {
                    SettingRow(
                        title: "Hold ⌃⌘ to drag, right-drag to resize, or scroll through workspaces",
                        note: controller.input.usesGestures && controller.accessScope == .chosenApps
                            ? "Mouse gestures need Override System Protections. They don’t work with Choose Apps."
                            : nil
                    ) {
                        Toggle(
                            "Mouse gestures",
                            isOn: Binding(
                                get: { controller.input.usesGestures },
                                set: { enabled in
                                    do { try controller.changeSnapping { $0.gestures = enabled } } catch {
                                        controller.notify(error.localizedDescription)
                                    }
                                })
                        ).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Ink.mark)
                    }.onAppear { controller.refreshAccess() }
                }
                if controller.currentShortcuts.contains(where: { Chord($0.keys, modal: true)?.types == true }) {
                    Divided {
                        SettingRow(title: "Type special characters with the right ⌥ key") {
                            Toggle(
                                "Type with the right Option key",
                                isOn: Binding(
                                    get: { controller.input.rightOptionTypes == true },
                                    set: { enabled in
                                        do {
                                            try controller.changeSnapping { $0.rightOptionTypes = enabled }
                                        } catch { controller.notify(error.localizedDescription) }
                                    })
                            ).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Ink.mark)
                        }
                        .help("Shortcuts with ⌥ then use the left key only")
                    }
                }
                if (controller.aero?.modes.count ?? 0) > 1 {
                    Divided {
                        SettingRow(title: "Show the keys of a mode when you pause in it") {
                            Toggle(
                                "Show the keys of a mode",
                                isOn: Binding(
                                    get: { controller.input.hidesModeKeys != true },
                                    set: { shown in
                                        do {
                                            try controller.changeSnapping {
                                                $0.hidesModeKeys = shown ? nil : true
                                            }
                                        } catch { controller.notify(error.localizedDescription) }
                                    })
                            ).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Ink.mark)
                        }
                    }
                }
                if let message = controller.aero?.warnings.first {
                    Divided { warning(message).foregroundStyle(Ink.muted) }
                }
                if !controller.conflicts.isEmpty {
                    Divided { warning("In use by another app or macOS").foregroundStyle(Ink.accent) }
                }
                if let secure = controller.secureInput {
                    Divided {
                        SettingRow(
                            title: "Secure Input is on. Letters, digits and symbols need ⌃ or ⌘ to work.",
                            note: secure.app.map { "macOS reports \($0)" }
                        ) {
                            Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                        }
                        .foregroundStyle(Ink.accent)
                        .help("Apps turn it on to keep a password private. It ends when they let go.")
                    }
                }
            }
            .card()
        }
        .onAppear { controller.checkSecureInput() }
        .onChange(of: controller.input.keymap) { _, _ in selectedMode = "main" }
        .onDisappear { if controller.recording != nil { controller.record(nil) } }
    }

    private var keymaps: some View {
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
        .popUp().fixedSize()
    }

    private var modifiers: some View {
        HStack(spacing: 10) {
            Text("Modifiers")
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
            .popUp().fixedSize()
        }
    }

    @ViewBuilder private func modes(_ profile: AeroProfile) -> some View {
        if search.isEmpty && profile.modes.count > 1 {
            let modes = Picker("Mode", selection: $selectedMode) {
                ForEach(profile.modes, id: \.self) { name in Text(name.capitalized).tag(name) }
            }.popUp()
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
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle").lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).frame(height: 38)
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

/// Options on top and every matching shortcut below, in two columns that
/// scroll together. A key stays close to what it does.
struct ShortcutPage<Options: View>: View {
    let controller: Controller
    let matches: [Shortcut]
    @ViewBuilder let options: Options

    private struct Group: Identifiable {
        let id: String
        let items: [Shortcut]
    }

    /// Fill the shorter column first, in the order of the keymap.
    private var columns: [[Group]] {
        let grouped = Dictionary(grouping: matches, by: \.group)
        var names: [String] = []
        for item in matches where !names.contains(item.group) { names.append(item.group) }
        for own in ["Saved", "Applications"] {
            if let index = names.firstIndex(of: own) { names.insert(names.remove(at: index), at: 0) }
        }
        var columns: [[Group]] = [[], []]
        var heights = [0, 0]
        for name in names {
            let items = grouped[name] ?? []
            let shorter = heights[1] < heights[0] ? 1 : 0
            columns[shorter].append(Group(id: name, items: items))
            heights[shorter] += items.count + 2
        }
        return columns
    }

    var body: some View {
        ScrollingPage {
            VStack(spacing: 22) {
                options
                if matches.isEmpty {
                    Text("No matching shortcuts").foregroundStyle(Ink.muted).padding(.top, 90)
                } else {
                    HStack(alignment: .top, spacing: 20) {
                        ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                            LazyVStack(spacing: 22) {
                                ForEach(column) { group in
                                    SettingsGroup(title: group.id) {
                                        ForEach(group.items) {
                                            ShortcutRow(controller: controller, binding: $0)
                                        }
                                        .padding(.horizontal, 4)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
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
                        if let bundle = binding.application {
                            ApplicationIcon(
                                label: WindowLabel(id: 0, name: binding.title, bundleID: bundle, pid: 0),
                                size: 20)
                        } else {
                            PlacementGlyph(command: binding.command)
                        }
                        Text(binding.title)
                    }
                }.buttonStyle(.plain).help(
                    binding.application != nil
                        ? "Go to this app or open it"
                        : controller.isPreview ? "Try in preview" : "Apply to the selected window")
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
                    if let bundle = binding.application {
                        Button("Remove app", role: .destructive) {
                            do { try controller.removeAppKey(bundle) } catch {
                                controller.notify(error.localizedDescription)
                            }
                        }
                    } else {
                        Button("Reset to default") { save(nil) }
                        Button("Disable") { save("off") }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 20, height: 26).contentShape(Rectangle())
                }
                .tint(Ink.muted).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .opacity(hovered ? 1 : 0)
                .accessibilityLabel("More actions for \(binding.title)")
                Button {
                    controller.record(binding.command)
                } label: {
                    Group {
                        if binding.keys == "off" {
                            if hovered {
                                Text("Add shortcut").foregroundStyle(Ink.muted)
                            } else {
                                Image(systemName: "plus").font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Ink.quiet)
                            }
                        } else {
                            Keycaps(keys: binding.keys)
                        }
                    }
                    .frame(minWidth: 40, minHeight: 28, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Record a new shortcut").accessibilityLabel("Change \(binding.title)")
                .accessibilityValue(binding.keys == "off" ? "No shortcut" : binding.keys)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 10).frame(height: 34)
        .background(hovered || isRecording ? Ink.selected : .clear, in: RoundedRectangle(cornerRadius: 8))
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
