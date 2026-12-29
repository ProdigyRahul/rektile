import SwiftUI

struct Sidebar: View {
    let controller: Controller

    var body: some View {
        // Empty workspaces without a name of their own share one compact row.
        let pages = controller.engine.pages
        let spare = pages.filter { controller.isSpare($0) }
        VStack(alignment: .leading, spacing: 0) {
            Brand().frame(width: 19, height: 17)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 10).frame(height: 52)
            search
            HStack {
                Text("Workspaces").font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.muted)
                Spacer()
                SymbolButton(symbol: "square.grid.2x2", title: "All workspaces", size: 22) {
                    controller.perform("overview")
                }
            }
            .padding(.leading, 10).padding(.trailing, 6).padding(.top, 16).padding(.bottom, 4)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(pages.filter { !spare.contains($0) }, id: \.self) { page in
                            DeskRow(controller: controller, page: page).id(page)
                        }
                        if !spare.isEmpty {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 27, maximum: 27), spacing: 4)],
                                alignment: .leading, spacing: 4
                            ) {
                                ForEach(spare, id: \.self) { page in
                                    SpareDesk(controller: controller, page: page).id(page)
                                }
                            }
                            .padding(.horizontal, 7).padding(.top, 6)
                        }
                    }
                }
                .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
                .onChange(of: controller.engine.page) { _, page in scroll.scrollTo(page) }
            }
            .padding(.bottom, 8)
            section("Shortcuts", "keyboard", .shortcuts, warning: !controller.conflicts.isEmpty)
            section("Snapping", "rectangle.lefthalf.inset.filled", .snapping)
            section("App rules", "macwindow.on.rectangle", .rules)
            section("General", "gearshape", .general)
        }
        .padding(.horizontal, 10).padding(.bottom, 12)
        .frame(width: 216)
        .foregroundStyle(Ink.text)
        .background(Ink.sidebar)
    }

    private var search: some View {
        let keys = controller.currentShortcuts.first { $0.command == "palette" }?.keys ?? "off"
        return Button {
            controller.perform("palette")
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").font(.system(size: 13)).frame(width: 20)
                Text("Search")
                Spacer()
                if keys != "off" {
                    Text(Chord.labels(keys).joined()).font(.system(size: 12)).foregroundStyle(Ink.quiet)
                }
            }
            .padding(.horizontal, 10).frame(height: 30)
        }
        .buttonStyle(QuietButton())
        .help("Find a window, layout or command")
    }

    private func section(
        _ title: String, _ symbol: String, _ tab: Controller.SettingsTab, warning: Bool = false
    ) -> some View {
        let selected = controller.section == .settings && controller.settingsTab == tab
        return Button {
            if controller.recording != nil { controller.record(nil) }
            controller.openSettings(tab)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 13)).frame(width: 20)
                Text(title).fontWeight(selected ? .medium : .regular)
                Spacer()
                if warning {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(Ink.accent)
                        .accessibilityLabel("Needs attention")
                }
            }
            .padding(.horizontal, 10).frame(height: 30)
        }
        .buttonStyle(QuietButton(selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Controller {
    /// Windows that belong to a workspace. The scratchpad belongs to none.
    func windows(on page: UInt64) -> [Tile] {
        engine.tiles.filter { $0.page == page && !$0.sleeping && $0.state.layer != 2 }
    }

    fileprivate func isSpare(_ page: UInt64) -> Bool {
        let key = engine.key(page)
        return key.count <= 2 && workspaceTitle(page) == "Workspace \(key)" && windows(on: page).isEmpty
    }

    fileprivate func receive(_ dropped: [String], on page: UInt64) -> Bool {
        guard let text = dropped.first, let source = UInt64(text) else { return false }
        return perform("place \(source) -- \(engine.key(page))")
    }
}

private struct DeskRow: View {
    let controller: Controller
    let page: UInt64
    @State private var targeted = false

    var body: some View {
        let selected = controller.section == .workspace && controller.engine.page == page
        let name = controller.workspaceTitle(page)
        let windows = controller.windows(on: page)
        let label = name + ", " + (windows.count == 1 ? "1 window" : "\(windows.count) windows")
        Button {
            controller.selectWorkspace(page)
        } label: {
            HStack(spacing: 9) {
                Group {
                    if windows.isEmpty {
                        RoundedRectangle(cornerRadius: 2.5).strokeBorder(Ink.quiet.opacity(0.6), lineWidth: 1)
                    } else if controller.engine.policy.manual {
                        Image(systemName: "macwindow.on.rectangle").font(.system(size: 13))
                            .foregroundStyle(selected ? Ink.mark : Ink.muted)
                    } else {
                        LayoutGlyph(
                            layout: controller.engine.arrangement(for: page),
                            count: controller.engine.tileCount(windows)
                        )
                        .foregroundStyle(selected ? Ink.mark : Ink.muted)
                    }
                }
                .frame(width: 19, height: 13).frame(width: 20)
                Text(name).fontWeight(selected ? .medium : .regular).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                HStack(spacing: -4) {
                    ForEach(windows.prefix(3), id: \.id) { tile in
                        ApplicationIcon(label: controller.labels[tile.id], size: 16)
                    }
                }
            }
            .padding(.horizontal, 10).frame(height: 30)
        }
        .buttonStyle(QuietButton(selected: selected || targeted))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(label).help(label)
        .dropDestination(for: String.self) { values, _ in
            controller.receive(values, on: page)
        } isTargeted: {
            targeted = $0
        }
    }
}

private struct SpareDesk: View {
    let controller: Controller
    let page: UInt64
    @State private var targeted = false

    var body: some View {
        let selected = controller.section == .workspace && controller.engine.page == page
        let name = controller.workspaceTitle(page)
        Button {
            controller.selectWorkspace(page)
        } label: {
            Text(controller.engine.key(page)).font(.system(size: 12, weight: .medium)).monospacedDigit()
                .foregroundStyle(selected || targeted ? Ink.text : Ink.muted)
                .frame(width: 27, height: 26)
        }
        .buttonStyle(QuietButton(selected: selected || targeted, radius: 6))
        .accessibilityLabel(name + ", empty").help(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .dropDestination(for: String.self) { values, _ in
            controller.receive(values, on: page)
        } isTargeted: {
            targeted = $0
        }
    }
}
