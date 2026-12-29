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
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
        .background(Ink.surface).foregroundStyle(Ink.text)
        .font(.system(size: 13))
        .tint(Ink.accent)
        // The middle of the title row is the one place without any control.
        .overlay(alignment: .top) {
            if let message = controller.message {
                let short = message.count < 60
                HStack(spacing: 12) {
                    Text(message).fixedSize(horizontal: short, vertical: true)
                    Button {
                        controller.message = nil
                    } label: {
                        Image(systemName: "xmark").frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss")
                }
                .foregroundStyle(.white).padding(.vertical, 10).padding(.leading, 15).padding(.trailing, 9)
                .frame(maxWidth: short ? nil : 372)
                .background(Color(white: 0.2), in: RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                .padding(.top, 7).padding(.leading, 216).padding(.trailing, 66)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            notice
            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 0) {
                    caption
                    WorkspaceMap(controller: controller).padding(.horizontal, 14)
                    Group {
                        if model.policy.dwindle || model.policy.manual {
                            WindowTools(controller: controller)
                        } else {
                            LayoutChooser(controller: controller)
                        }
                    }
                    .padding(.vertical, 14)
                }
                .background(Ink.stage, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Inspector(controller: controller).frame(width: 212)
            }
            .frame(maxHeight: .infinity)
        }
        .alert("Another tiling app is running", isPresented: $showConflict) {
            Button("Cancel", role: .cancel) {}
            Button("Start anyway") { controller.start() }
        } message: {
            Text("Pause the other window manager first to keep the two apps from moving the same windows.")
        }
    }

    /// What needs an answer before tiling can work, one thing at a time.
    @ViewBuilder private var notice: some View {
        Group {
            if controller.mode == .waiting {
                let pane = controller.access.pane
                AccessNotice(symbol: "lock.open", title: "Allow Rektile in \(pane.path).", detail: pane.steps) {
                    Button("Open Settings") { Accessibility.openSettings() }
                    Button("Cancel") { controller.cancelWaiting() }
                }
                .help(pane.alternative ?? "")
            } else if let issue = controller.settingsIssue {
                AccessNotice(symbol: "exclamationmark.circle", title: issue) {
                    Button("Show file") { controller.revealConfig() }
                    Button("Reload") { controller.perform("reload") }
                }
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
        }
        .padding(.bottom, 14)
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
                HStack(spacing: 6) {
                    Text(controller.windowName).pageTitle()
                    Image(systemName: controller.aero == nil ? "chevron.down" : "keyboard").font(
                        .system(size: 10, weight: .semibold)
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
        }.frame(height: 52)
    }

    /// Above the displays: what they show, and what fits no other place.
    private var caption: some View {
        HStack(spacing: 7) {
            Text(
                controller.isLive
                    ? (controller.currentDisplay?.name ?? "Display")
                    : (controller.isPreview ? "Preview" : "Paused")
            )
            .fontWeight(.medium).lineLimit(1)
            if model.effective != model.arrangement && !model.workspace.scrolling && !model.policy.manual {
                Text("Using \(model.effective.title) to fit window sizes").foregroundStyle(Ink.muted)
                    .lineLimit(1).help("Your chosen layout returns as soon as the windows fit.")
            }
            Spacer()
            if model.policy.tab_bar == 0, !model.groupMembers.isEmpty { GroupNavigator(controller: controller) }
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
            // Those behind the tabs of a group count too.
            let count = model.tiles.filter { $0.page == model.page && !$0.sleeping }.count
            Text(count == 1 ? "1 window" : "\(count) windows")
                .monospacedDigit().foregroundStyle(Ink.muted)
            if controller.isPreview {
                SymbolButton(symbol: "plus", title: "Add preview window", size: 24) {
                    controller.changePreviewCount(1)
                }.disabled(model.tiles.filter { $0.page == model.page && !$0.sleeping }.count >= 12)
            }
        }
        .padding(.leading, 16).padding(.trailing, 10).frame(height: 42)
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
