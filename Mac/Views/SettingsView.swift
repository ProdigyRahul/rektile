import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var controller: Controller
    @State private var filter = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Settings").font(.system(size: 23, weight: .semibold))
                Spacer()
                Button("Done") { controller.section = .workspace }
                    .buttonStyle(PrimaryButton()).keyboardShortcut(.cancelAction)
            }.frame(height: 34)
            HStack(spacing: 5) {
                tab("Shortcuts", .shortcuts)
                tab("Snapping", .snapping)
                tab("App rules", .rules)
                tab("General", .general)
                Spacer()
                if controller.settingsTab == .shortcuts || controller.settingsTab == .snapping {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
                        TextField("Search shortcuts", text: $filter).textFieldStyle(.plain)
                        if !filter.isEmpty {
                            SymbolButton(symbol: "xmark.circle.fill", title: "Clear search", size: 20) {
                                filter = ""
                            }
                        }
                    }
                    .padding(.horizontal, 10).frame(width: 210, height: 30)
                    .background(Ink.input, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            Group {
                switch controller.settingsTab {
                case .shortcuts: ShortcutList(controller: controller, search: filter)
                case .snapping: SnappingSettings(controller: controller, search: filter)
                case .rules: Rules(controller: controller)
                case .general:
                    // The scroll bar sits in the margin, clear of the controls.
                    ScrollView { General(controller: controller).padding(.trailing, 12) }
                        .scrollBounceBehavior(.basedOnSize).padding(.trailing, -12)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .onDisappear { if controller.recording != nil { controller.record(nil) } }
    }

    private func tab(_ title: String, _ tab: Controller.SettingsTab) -> some View {
        let selected = controller.settingsTab == tab
        return Button {
            controller.record(nil)
            controller.settingsTab = tab
        } label: {
            Text(title).font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected ? Ink.text : Ink.muted)
                .padding(.horizontal, 12).frame(height: 30)
        }
        .buttonStyle(QuietButton(selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct General: View {
    let controller: Controller
    @AppStorage("autoResume") private var autoResume = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Startup").sectionTitle()
            option(
                "Open Rektile at login",
                Binding(
                    get: { controller.startsAtLogin }, set: { controller.setLogin($0) }))
            option("Start tiling automatically on launch", $autoResume)
            Hairline()
            Text("Windows").sectionTitle()
            option(
                "Remove margins around a single tile",
                Binding(
                    get: { controller.config.smart }, set: { controller.perform($0 ? "smart on" : "smart off") }
                ))
            HStack {
                Text("Largest width for a single window")
                Spacer()
                Picker(
                    "Largest width for a single window",
                    selection: Binding(
                        get: { controller.config.soloWidth }, set: { controller.perform("solo-width \($0)") })
                ) {
                    Text("No limit").tag(UInt16(0))
                    ForEach(widths, id: \.self) { Text("\($0) pt").tag($0) }
                }.labelsHidden().fixedSize()
            }
            .disabled(controller.input.keymap.manual)
            .help(
                controller.input.keymap.manual
                    ? "Used by keymaps that tile windows" : "Centers the window when the display is wider")
            option(
                "Open new windows floating",
                Binding(
                    get: { controller.config.floatNewWindows }, set: { controller.setFloatNewWindows($0) })
            )
            .disabled(controller.input.keymap.manual)
            .help(
                controller.input.keymap.manual
                    ? "Used by keymaps that tile windows" : "New windows keep their size. App rules come first")
            let imported = controller.aero?.focusMouse == true
            option(
                "Focus the window under the pointer",
                Binding(
                    get: { controller.focusFollowsMouse }, set: { controller.setFocusFollowsMouse($0) })
            )
            .disabled(imported || controller.input.keymap.manual)
            .help(
                controller.input.keymap.manual
                    ? "Used by keymaps that tile windows"
                    : imported ? "Turned on in your AeroSpace configuration" : "Waits until the pointer rests")
            HStack {
                Label(controller.access.pane.title, systemImage: "hand.raised")
                Spacer()
                Text(controller.accessStatus).foregroundStyle(Ink.muted)
                Button("Open Settings") { Accessibility.openSettings() }
            }
            Hairline()
            WorkspaceOptions(controller: controller)
            Hairline()
            HStack {
                Text("Configuration").sectionTitle()
                Spacer()
                Button("Show in Finder") { controller.revealConfig() }
                Button("Reload") {
                    if controller.perform("reload") { controller.notify("Settings reloaded.") }
                }
            }
            Text("~/.config/\(BuildInfo.directory)/config.json").textSelection(.enabled).foregroundStyle(
                Ink.muted)
            Spacer(minLength: 0)
            Text(BuildInfo.label).font(.system(size: 12)).foregroundStyle(Ink.muted)
        }
        .onAppear {
            controller.refreshLoginStatus()
            controller.refreshAccess()
        }
        .disabled(controller.lockedPreview)
        .toggleStyle(.switch).controlSize(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Include a width set in the file or with a command.
    private var widths: [UInt16] {
        let common: [UInt16] = [1200, 1440, 1680, 1920, 2560]
        let current = controller.config.soloWidth
        return current == 0 || common.contains(current) ? common : (common + [current]).sorted()
    }

    private func option(_ title: String, _ enabled: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: enabled).labelsHidden()
        }
    }
}

private struct Rules: View {
    let controller: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Choose how new windows open.").foregroundStyle(Ink.muted)
                Spacer()
                Button {
                    add()
                } label: {
                    Label("Add app", systemImage: "plus")
                }
            }
            Hairline()
            if controller.effectiveRules.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "macwindow.on.rectangle").font(.system(size: 30)).foregroundStyle(
                        Ink.muted)
                    Text("All apps follow the current layout").sectionTitle()
                    Button("Choose an app") { add() }.buttonStyle(PrimaryButton())
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(controller.effectiveRules) { rule in
                            let inherited = !controller.config.rules.contains { $0.id == rule.id }
                            RuleRow(controller: controller, rule: rule)
                                .disabled(inherited)
                                .help(inherited ? "Defined in your AeroSpace configuration" : rule.bundleID)
                        }
                    }
                }
            }
        }
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Add app"
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url)?.bundleIdentifier
        else { return }
        do {
            try controller.editSettings { $0.rules.append(.init(bundleID: bundle, behavior: .tile)) }
        } catch { controller.notify(error.localizedDescription) }
    }
}

private struct RuleRow: View {
    let controller: Controller
    let rule: AppRule

    private var name: String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: rule.bundleID)?.deletingPathExtension()
            .lastPathComponent ?? rule.bundleID
    }

    var body: some View {
        HStack(spacing: 10) {
            ApplicationIcon(label: WindowLabel(id: 0, name: name, bundleID: rule.bundleID, pid: 0), size: 30)
            Text(name).lineLimit(1).help(rule.bundleID)
            Spacer()
            Picker(
                "Behavior",
                selection: Binding(
                    get: { rule.behavior },
                    set: { behavior in
                        update { item in
                            item.behavior = behavior
                            if behavior == .ignore { item.workspace = nil }
                        }
                    })
            ) {
                ForEach(AppRule.Behavior.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }.labelsHidden().frame(width: 105)
            Picker(
                "Workspace",
                selection: Binding(
                    get: { rule.workspace ?? 0 },
                    set: { number in
                        update { $0.workspace = number == 0 ? nil : number }
                    })
            ) {
                Text("Current workspace").tag(0)
                ForEach(controller.engine.pages, id: \.self) {
                    Text(controller.workspaceTitle($0)).tag(Int($0))
                }
            }.labelsHidden().frame(width: 178).disabled(rule.behavior == .ignore)
            SymbolButton(symbol: "trash", title: "Remove rule") {
                do { try controller.editSettings { $0.rules.removeAll { $0.id == rule.id } } } catch {
                    controller.notify(error.localizedDescription)
                }
            }
        }.frame(height: 42)
    }

    private func update(_ edit: (inout AppRule) -> Void) {
        do {
            try controller.editSettings { config in
                if let index = config.rules.firstIndex(where: { $0.id == rule.id }) {
                    edit(&config.rules[index])
                }
            }
        } catch { controller.notify(error.localizedDescription) }
    }
}
