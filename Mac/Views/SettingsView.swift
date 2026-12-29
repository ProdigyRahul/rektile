import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var controller: Controller
    @State private var filter = ""

    private var searchable: Bool {
        controller.settingsTab == .shortcuts || controller.settingsTab == .snapping
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(controller.settingsTab.title).pageTitle()
                Spacer()
                if searchable { SearchField(prompt: "Search shortcuts", text: $filter) }
            }
            .frame(height: 52)
            Group {
                switch controller.settingsTab {
                case .shortcuts: ShortcutList(controller: controller, search: filter)
                case .snapping: SnappingSettings(controller: controller, search: filter)
                case .rules: Rules(controller: controller)
                case .general: ScrollingPage { General(controller: controller) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.bottom, -20)
        }
        .background {
            Button("Back to the workspace") { controller.section = .workspace }
                .keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
        .onChange(of: controller.settingsTab) { filter = "" }
        .onDisappear { if controller.recording != nil { controller.record(nil) } }
    }
}

extension Controller.SettingsTab {
    var title: String {
        switch self {
        case .shortcuts: "Shortcuts"
        case .snapping: "Snapping"
        case .rules: "App rules"
        case .general: "General"
        }
    }
}

private struct General: View {
    let controller: Controller
    @AppStorage("autoResume") private var autoResume = false

    var body: some View {
        let manual = controller.input.keymap.manual
        HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 22) {
                SettingsGroup(title: "Windows") {
                    option(
                        "Open new windows floating",
                        Binding(
                            get: { controller.config.floatNewWindows },
                            set: { controller.setFloatNewWindows($0) })
                    )
                    .disabled(manual)
                    .help(only(manual, "New windows keep their size. App rules come first"))
                    let imported = controller.aero?.focusMouse == true
                    Divided {
                        option(
                            "Focus the window under the pointer",
                            Binding(
                                get: { controller.focusFollowsMouse },
                                set: { controller.setFocusFollowsMouse($0) })
                        )
                        .disabled(imported || manual)
                        .help(
                            imported && !manual
                                ? "Turned on in your AeroSpace configuration"
                                : only(manual, "Waits until the pointer rests"))
                    }
                    Divided {
                        SettingRow(title: "Outline the window you are using") {
                            Picker(
                                "Outline the window you are using",
                                selection: Binding(
                                    get: { controller.input.outline },
                                    set: { mode in
                                        do { try controller.setOutline(mode) } catch {
                                            controller.notify(error.localizedDescription)
                                        }
                                    })
                            ) {
                                Text("Off").tag(FocusOutline.Mode?.none)
                                Text("After a switch").tag(FocusOutline.Mode?.some(.flash))
                                Text("Always").tag(FocusOutline.Mode?.some(.always))
                            }.popUp().fixedSize()
                        }
                    }
                    Divided {
                        option(
                            "Remove margins around a single window",
                            Binding(
                                get: { controller.config.smart },
                                set: { controller.perform($0 ? "smart on" : "smart off") }
                            ))
                    }
                    Divided {
                        SettingRow(title: "Largest width of a single window") {
                            Picker(
                                "Largest width of a single window",
                                selection: Binding(
                                    get: { controller.config.soloWidth },
                                    set: { controller.perform("solo-width \($0)") })
                            ) {
                                Text("No limit").tag(UInt16(0))
                                ForEach(widths, id: \.self) { Text("\($0) pt").tag($0) }
                            }.popUp().fixedSize()
                        }
                        .disabled(manual)
                        .help(only(manual, "Centers the window when the display is wider"))
                    }
                    Divided {
                        option(
                            "Show tabs above grouped windows",
                            Binding(
                                get: { controller.input.hidesTabs != true },
                                set: { value in
                                    do { try controller.setShowsTabs(value) } catch {
                                        controller.notify(error.localizedDescription)
                                    }
                                })
                        )
                        .disabled(manual)
                        .help(only(manual, "Click a tab to bring its window to the front"))
                    }
                    Divided {
                        option(
                            "Keep floating windows above other tiles",
                            Binding(
                                get: { controller.input.liftsFloats == true },
                                set: { value in
                                    do { try controller.setLiftsFloats(value) } catch {
                                        controller.notify(error.localizedDescription)
                                    }
                                })
                        )
                        .disabled(manual)
                        .help(only(manual, "The window you are using can still cover them"))
                    }
                }
                SettingsGroup(title: "Workspaces") { WorkspaceOptions(controller: controller) }
            }
            VStack(spacing: 22) {
                SettingsGroup(title: "Displays") { DisplayOptions(controller: controller) }
                startup
                system
            }
        }
        .onAppear {
            controller.refreshLoginStatus()
            controller.refreshAccess()
        }
        .disabled(controller.lockedPreview)
        .toggleStyle(.switch).controlSize(.small).tint(Ink.mark)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var startup: some View {
        SettingsGroup(title: "Startup") {
            option(
                "Open Rektile at login",
                Binding(
                    get: { controller.startsAtLogin }, set: { controller.setLogin($0) }))
            Divided { option("Start tiling when Rektile opens", $autoResume) }
        }
    }

    private var system: some View {
        SettingsGroup(title: "System") {
            SettingRow(title: controller.access.pane.title) {
                Text(controller.accessStatus).foregroundStyle(Ink.muted)
                Button("Open Settings") { Accessibility.openSettings() }
            }
            Divided {
                SettingRow(title: "Settings file") {
                    Button("Show in Finder") { controller.revealConfig() }
                    Button("Reload") {
                        if controller.perform("reload") { controller.notify("Settings reloaded.") }
                    }
                }
                .help("~/.config/\(BuildInfo.directory)/config.json")
            }
            Divided {
                SettingRow(title: "Version") {
                    Text(BuildInfo.label).foregroundStyle(Ink.muted).textSelection(.enabled)
                }
            }
        }
    }

    private func only(_ manual: Bool, _ text: String) -> String {
        manual ? "Used by keymaps that tile windows" : text
    }

    /// Include a width set in the file or with a command.
    private var widths: [UInt16] {
        let common: [UInt16] = [1200, 1440, 1680, 1920, 2560]
        let current = controller.config.soloWidth
        return current == 0 || common.contains(current) ? common : (common + [current]).sorted()
    }

    private func option(_ title: String, _ enabled: Binding<Bool>) -> some View {
        SettingRow(title: title) { Toggle(title, isOn: enabled).labelsHidden() }
    }
}

private struct Rules: View {
    let controller: Controller

    var body: some View {
        let rules = controller.effectiveRules
        let suggested = controller.suggestedRules
        if rules.isEmpty && suggested.isEmpty {
            VStack(spacing: 20) {
                VStack(spacing: 14) {
                    Image(systemName: "macwindow.on.rectangle").font(.system(size: 28)).foregroundStyle(
                        Ink.quiet)
                    Text("Every app follows the current layout").sectionTitle()
                    Button("Add an app") { add() }.buttonStyle(PrimaryButton())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                suggestions
            }
            .padding(.bottom, 20)
        } else {
            ScrollingPage {
                VStack(alignment: .leading, spacing: 14) {
                    if !suggested.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(suggested) { rule in
                                if rule.id != suggested.first?.id { Hairline().padding(.leading, 52) }
                                SuggestedRule(controller: controller, rule: rule)
                            }
                        }
                        .card()
                    }
                    if !rules.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(rules) { rule in
                                let inherited = !controller.config.rules.contains { $0.id == rule.id }
                                if rule.id != rules.first?.id { Hairline().padding(.leading, 52) }
                                RuleRow(controller: controller, rule: rule)
                                    .disabled(inherited)
                                    .help(inherited ? "Defined in your AeroSpace configuration" : rule.bundleID)
                            }
                        }
                        .card()
                    }
                    Button {
                        add()
                    } label: {
                        Label("Add an app", systemImage: "plus")
                    }
                    suggestions.padding(.top, 8)
                }
            }
        }
    }

    private var suggestions: some View {
        let manual = controller.input.keymap.manual
        return SettingRow(
            title: "Suggest rules",
            note: "When you float or move new windows of an app the same way three times"
        ) {
            Toggle(
                "Suggest rules",
                isOn: Binding(
                    get: { controller.input.suggestsRules != false },
                    set: { value in
                        do { try controller.setSuggestsRules(value) } catch {
                            controller.notify(error.localizedDescription)
                        }
                    })
            ).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Ink.mark)
        }
        .card()
        .disabled(manual || controller.lockedPreview)
    }

    private func add() {
        guard let bundle = InstalledApplication.choose(prompt: "Add app") else { return }
        do {
            try controller.editSettings { $0.rules.append(.init(bundleID: bundle, behavior: .tile)) }
        } catch { controller.notify(error.localizedDescription) }
    }
}

private struct SuggestedRule: View {
    let controller: Controller
    let rule: AppRule

    var body: some View {
        HStack(spacing: 10) {
            ApplicationIcon(label: WindowLabel(id: 0, name: "", bundleID: rule.bundleID, pid: 0), size: 28)
            Text(controller.question(for: rule)).lineLimit(1)
            Spacer()
            Button("No") { controller.declineRule(rule) }
            Button("Always") { controller.acceptRule(rule) }
        }
        .padding(.horizontal, 14).frame(height: 48)
    }
}

private struct RuleRow: View {
    let controller: Controller
    let rule: AppRule
    // Looking up an app asks another process, so do it once per row.
    @State private var name = ""

    var body: some View {
        HStack(spacing: 10) {
            ApplicationIcon(label: WindowLabel(id: 0, name: name, bundleID: rule.bundleID, pid: 0), size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).lineLimit(1).help(rule.bundleID)
                if !rule.shortcuts {
                    Text("Shortcuts off").font(.system(size: 11)).foregroundStyle(Ink.muted)
                }
            }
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
            }.popUp().frame(width: 105)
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
                if let number = rule.workspace, number > controller.engine.pages.count {
                    Text("Workspace \(number), not in this keymap").tag(number)
                }
            }.popUp().frame(width: 178).disabled(rule.behavior == .ignore)
            Menu {
                Toggle(
                    "Turn off shortcuts in this app",
                    isOn: Binding(get: { !rule.shortcuts }, set: { off in update { $0.shortcuts = !off } }))
                Divider()
                Button("Remove rule", role: .destructive) {
                    do { try controller.editSettings { $0.rules.removeAll { $0.id == rule.id } } } catch {
                        controller.notify(error.localizedDescription)
                    }
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 24, height: 22).contentShape(Rectangle())
            }
            .tint(Ink.muted).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("More for \(name)")
        }
        .padding(.leading, 14).padding(.trailing, 8).frame(height: 48)
        .onAppear {
            let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: rule.bundleID)
            name = app?.deletingPathExtension().lastPathComponent ?? rule.bundleID
        }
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
