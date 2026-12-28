import SwiftUI

struct Sidebar: View {
    let controller: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Brand().frame(width: 23, height: 21)
                Text("Raktile").font(.system(size: 17, weight: .semibold))
            }
            .padding(.horizontal, 12).padding(.top, 47)
            Text("Workspaces").font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.muted)
                .padding(.horizontal, 12).padding(.top, 28).padding(.bottom, 9)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(controller.engine.pages, id: \.self) { page in
                            DeskRow(controller: controller, page: page).id(page)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: controller.engine.page) { _, page in scroll.scrollTo(page) }
            }
            .padding(.bottom, 8)
            footer("keyboard", "Shortcuts", .shortcuts)
            footer("gearshape", "Settings", .general)
        }
        .padding(.horizontal, 12).padding(.bottom, 15)
        .frame(width: controller.engine.names.count > 9 ? 233 : 215)
        .foregroundStyle(Ink.text)
        .background(Ink.sidebar)
    }

    private func footer(_ symbol: String, _ title: String, _ tab: Controller.SettingsTab) -> some View {
        Button {
            controller.openSettings(tab)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 14)).frame(width: 20)
                Text(title)
                Spacer()
                if tab == .shortcuts, !controller.conflicts.isEmpty {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(Ink.accent)
                }
            }
            .padding(.horizontal, 10).frame(height: 34)
        }
        .buttonStyle(
            QuietButton(
                selected: controller.section == .settings
                    && (tab == .shortcuts
                        ? controller.settingsTab == .shortcuts : controller.settingsTab != .shortcuts)
            ))
    }
}

private struct DeskRow: View {
    let controller: Controller
    let page: UInt64
    @State private var targeted = false

    private var selected: Bool { controller.section == .workspace && controller.engine.page == page }
    private var name: String { controller.workspaceTitle(page) }
    private var countLabel: String { windows.count == 1 ? "1 window" : "\(windows.count) windows" }
    private var windows: [Tile] {
        controller.engine.tiles.filter { $0.page == page && !$0.sleeping && $0.state.layer != 2 }
    }

    var body: some View {
        Button {
            controller.selectWorkspace(page)
        } label: {
            HStack(spacing: 7) {
                if windows.isEmpty {
                    Image(systemName: "rectangle.dashed").font(.system(size: 14))
                        .foregroundStyle(Ink.quiet).frame(width: 19)
                } else {
                    LayoutGlyph(layout: controller.engine.arrangement(for: page))
                        .foregroundStyle(selected ? Ink.mark : Ink.muted).frame(width: 17, height: 12)
                        .frame(width: 19)
                }
                Text(name).lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.94)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer(minLength: 0)
                HStack(spacing: -4) {
                    ForEach(windows.prefix(3), id: \.id) { tile in
                        ApplicationIcon(label: controller.labels[tile.id], size: 17)
                    }
                }
            }
            .padding(.horizontal, 10).frame(height: controller.engine.pages.count > 9 ? 32 : 35)
        }
        .buttonStyle(QuietButton(selected: selected || targeted))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("\(name), \(countLabel)")
        .help("\(name), \(countLabel)")
        .dropDestination(for: String.self) { values, _ in
            guard let text = values.first, let source = UInt64(text) else { return false }
            return controller.perform("place \(source) -- \(controller.engine.key(page))")
        } isTargeted: {
            targeted = $0
        }
    }
}
