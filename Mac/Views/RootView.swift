import SwiftUI

struct RootView: View {
    @Bindable var controller: Controller

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(controller: controller)
            Group {
                switch controller.section {
                case .workspace: WorkspaceView(controller: controller)
                case .settings: SettingsView(controller: controller)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 32).padding(.top, 33).padding(.bottom, 28)
        }
        .background(Ink.surface).foregroundStyle(Ink.text)
        .font(.system(size: 13))
        .tint(Ink.accent)
        .overlay(alignment: .bottomTrailing) {
            if let message = controller.message {
                HStack(spacing: 12) {
                    Text(message).fixedSize(horizontal: false, vertical: true)
                    Button {
                        controller.message = nil
                    } label: {
                        Image(systemName: "xmark").frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss")
                }
                .foregroundStyle(.white).padding(.vertical, 10).padding(.leading, 15).padding(.trailing, 9)
                .frame(maxWidth: 410)
                .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                .padding(20)
            }
        }
        .ignoresSafeArea()
        .sheet(item: $controller.editingPlan) { plan in
            PlanEditor(controller: controller, draft: plan)
        }
    }
}

private struct WorkspaceView: View {
    let controller: Controller
    @State private var editingName = false
    @State private var proposedName = ""
    @State private var showConflict = false
    @FocusState private var focused: Bool

    private var model: Engine { controller.engine }
    private var compact: Bool {
        controller.mode == .waiting || controller.settingsIssue != nil || !controller.blockedApps.isEmpty
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if controller.mode == .waiting {
                let pane = controller.access.pane
                AccessNotice(symbol: "lock.open", title: "Allow Rektile in \(pane.path).", detail: pane.steps) {
                    Button("Open Settings") { Accessibility.openSettings() }
                    Button("Cancel") { controller.cancelWaiting() }
                }
                .help(pane.alternative ?? "")
            } else if let issue = controller.settingsIssue {
                HStack {
                    Text(issue).lineLimit(2).foregroundStyle(Ink.accent)
                    Spacer()
                    Button("Show file") { controller.revealConfig() }
                    Button("Reload") { controller.perform("reload") }
                }
                .padding(.top, 14)
            } else if !controller.blockedApps.isEmpty {
                let apps = controller.blockedApps
                AccessNotice(
                    symbol: "lock", title: "Rektile can’t arrange \(apps.summary).",
                    detail: controller.access.pane.remedy(for: apps)
                ) {
                    Button("Open Settings") { Accessibility.openSettings() }
                }
                .help(Set(apps.map(\.name)).sorted().joined(separator: ", "))
            }
            HStack(alignment: .top, spacing: 26) {
                VStack(spacing: 12) {
                    previewToolbar
                    WorkspaceMap(controller: controller)
                }
                Group {
                    if controller.input.keymap.manual {
                        ManualInspector(controller: controller)
                    } else {
                        Inspector(controller: controller, compact: compact)
                    }
                }.frame(width: 206).padding(.top, 4)
            }
            .frame(maxHeight: .infinity)
            .padding(.top, compact ? 12 : 24)
            HStack(spacing: 6) {
                Text(
                    controller.input.keymap.manual
                        ? "Snap windows" : (model.policy.dwindle ? "Window controls" : "Layout")
                ).sectionTitle()
                if model.effective != model.arrangement && !model.workspace.scrolling && !model.policy.manual {
                    Text("Using \(model.effective.title) to fit window sizes")
                        .font(.system(size: 12)).foregroundStyle(Ink.muted)
                        .help("Your chosen layout returns as soon as the windows fit.")
                }
                Spacer()
                if model.policy.dwindle {
                    if !model.groupMembers.isEmpty {
                        Button("Leave group") { controller.perform("group leave") }.buttonStyle(.borderless)
                            .padding(.trailing, 12)
                    }
                    if model.selected != 0 {
                        Button(
                            model.selectedTile?.state.layer == 3
                                ? "Return from scratchpad" : "Send to scratchpad"
                        ) {
                            controller.perform("scratchpad move", activate: true)
                        }.buttonStyle(.borderless)
                    }
                } else if let binding = controller.currentShortcuts.first(where: { $0.command == "cycle" }),
                    binding.keys != "off"
                {
                    Button {
                        controller.perform("cycle")
                    } label: {
                        HStack(spacing: 7) {
                            Text("Cycle").font(.system(size: 12)).foregroundStyle(Ink.muted)
                            Keycaps(keys: binding.keys)
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Cycle to the next layout")
                }
            }
            .padding(.top, compact ? 12 : 25).padding(.bottom, compact ? 9 : 11)
            if model.policy.dwindle || model.policy.manual {
                WindowTools(controller: controller)
            } else {
                LayoutChooser(controller: controller)
            }
        }
        .alert("Another tiling app is running", isPresented: $showConflict) {
            Button("Cancel", role: .cancel) {}
            Button("Start anyway") { controller.start() }
        } message: {
            Text("Pause the other window manager first to keep the two apps from moving the same windows.")
        }
    }

    private var header: some View {
        HStack(spacing: 5) {
            Button {
                if controller.aero != nil || model.page > UInt64(controller.config.workspaces.count) {
                    controller.openSettings(.shortcuts)
                    return
                }
                proposedName = controller.config.workspaces[Int(model.page) - 1].name
                editingName = true
            } label: {
                HStack(spacing: 8) {
                    Text(controller.windowName).font(.system(size: 23, weight: .semibold)).lineLimit(1)
                    Image(systemName: controller.aero == nil ? "chevron.down" : "keyboard").font(
                        .system(size: 11, weight: .semibold)
                    )
                    .foregroundStyle(Ink.muted)
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(controller.aero == nil ? "Rename workspace" : "Review active shortcuts")
            .popover(isPresented: $editingName, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Workspace name").sectionTitle()
                    TextField("Workspace \(model.page)", text: $proposedName)
                        .textFieldStyle(.roundedBorder).focused($focused)
                        .onSubmit(rename).onAppear { focused = true }
                    HStack {
                        Spacer()
                        Button("Cancel") { editingName = false }.keyboardShortcut(.cancelAction)
                        Button("Save", action: rename).keyboardShortcut(.defaultAction)
                    }
                }.frame(width: 235).padding(16)
            }
            Spacer()
            if controller.bindingMode != "main" {
                Button("Leave \(controller.bindingMode) mode") { controller.perform("mode main") }
                    .buttonStyle(.bordered)
            }
            SymbolButton(symbol: "magnifyingglass", title: "Quick actions") { controller.perform("palette") }
                .padding(.trailing, 6)
            SymbolButton(symbol: "arrow.uturn.backward", title: "Undo") { controller.perform("undo") }
                .disabled(!controller.history.canUndo)
            SymbolButton(symbol: "arrow.uturn.forward", title: "Redo") { controller.perform("redo") }
                .disabled(!controller.history.canRedo)
            if controller.lockedPreview {
                Button("Reset preview") { controller.resetPreview() }.buttonStyle(PrimaryButton()).padding(
                    .leading, 10)
            } else if controller.mode != .waiting {
                Button {
                    if controller.isLive {
                        controller.pause()
                    } else if controller.hasCompetitor {
                        showConflict = true
                    } else {
                        controller.start()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: controller.isLive ? "pause.fill" : "play.fill").font(
                            .system(size: 10))
                        Text(
                            controller.isLive
                                ? "Pause tiling"
                                : (controller.mode == .paused ? "Resume tiling" : "Start tiling"))
                    }
                }
                .buttonStyle(PrimaryButton())
                .disabled(controller.busy)
                .padding(.leading, 10)
                .help(
                    controller.isLive ? "Restore windows and release shortcuts" : "Arrange windows on your Mac")
            }
        }.frame(height: 34)
    }

    private var previewToolbar: some View {
        HStack(spacing: 7) {
            Image(systemName: controller.isLive ? "display" : "rectangle.on.rectangle")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Ink.muted)
                .accessibilityHidden(true)
            if controller.isLive && model.screens.count > 1 {
                Menu(controller.currentDisplay?.name ?? "Display") {
                    ForEach(model.screens, id: \.id) { screen in
                        let title = controller.displays.first { $0.id == screen.id }?.name ?? "Display"
                        Button(title) { controller.selectWorkspace(screen.page) }
                    }
                }.menuStyle(.borderlessButton).fixedSize()
            } else {
                Text(
                    controller.isLive
                        ? (controller.currentDisplay?.name ?? "Display")
                        : (controller.isPreview ? "Preview" : "Paused")
                )
                .sectionTitle()
            }
            Spacer()
            if !model.groupMembers.isEmpty { GroupNavigator(controller: controller) }
            if model.workspace.scrolling {
                SymbolButton(symbol: "chevron.left", title: "Previous column", size: 22) {
                    controller.perform("focus --wrap-around left", activate: true)
                }
                SymbolButton(symbol: "chevron.right", title: "Next column", size: 22) {
                    controller.perform("focus --wrap-around right", activate: true)
                }
            }
            if controller.isPreview {
                SymbolButton(symbol: "minus", title: "Remove selected preview window", size: 24) {
                    controller.changePreviewCount(-1)
                }.disabled(model.selected == 0)
            }
            Text("\(model.visibleTiles.count) \(model.visibleTiles.count == 1 ? "window" : "windows")")
                .monospacedDigit().foregroundStyle(Ink.muted)
            if controller.isPreview {
                SymbolButton(symbol: "plus", title: "Add preview window", size: 24) {
                    controller.changePreviewCount(1)
                }.disabled(model.tiles.filter { $0.page == model.page && !$0.sleeping }.count >= 12)
            }
        }
        .frame(height: 24)
    }

    private func rename() {
        guard controller.aero == nil, model.page <= UInt64(controller.config.workspaces.count) else { return }
        let index = Int(model.page) - 1
        do {
            try controller.editSettings {
                $0.workspaces[index].name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            editingName = false
        } catch { controller.notify(error.localizedDescription) }
    }
}
