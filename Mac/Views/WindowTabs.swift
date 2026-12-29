import SwiftUI

extension Engine {
    /// Windows that share one tile, in the order of their tabs.
    struct TabGroup: Equatable, Identifiable {
        let id: UInt64
        let windows: [UInt64]
        let front: UInt64
        /// The engine keeps this space free above the windows. It has no
        /// height if the tabs are turned off.
        let bar: CGRect
    }

    /// The number of tiles that these windows of one workspace take.
    func tileCount(_ windows: [Tile]) -> Int {
        let tabbed = Set(groups.filter { $0.style == 8 }.map(\.id))
        let grouped = windows.filter { !$0.floating && tabbed.contains($0.parent) }
        return windows.count - grouped.count + Set(grouped.map(\.parent)).count
    }

    func tabGroups(on page: UInt64) -> [TabGroup] {
        let height = CGFloat(policy.tab_bar)
        guard !groups.isEmpty, page > 0, page <= desks.count, desks[Int(page) - 1].zoomed == 0
        else { return [] }
        return groups.filter { $0.page == page && $0.style == 8 }.compactMap { group in
            let all = tiles.filter { $0.parent == group.id }
            let members = all.filter { !$0.sleeping && !$0.floating }
            // The engine leaves out the tabs while only one window is there.
            guard members.count > 1 || all.count == 1,
                let front = members.first(where: { !$0.state.concealed })
            else { return nil }
            let frame = front.frame.rect
            return TabGroup(
                id: group.id, windows: members.map(\.id), front: front.id,
                bar: CGRect(x: frame.minX, y: frame.minY - height, width: frame.width, height: height))
        }
    }
}

struct TabStrip: View {
    struct Tab: Equatable, Identifiable {
        let id: UInt64
        let label: WindowLabel?
        /// Tells windows of the same app apart. Titles may be private.
        let number: Int?
        let front: Bool

        @MainActor static func all(in group: Engine.TabGroup, labels: [UInt64: WindowLabel]) -> [Tab] {
            let names = group.windows.map { labels[$0]?.name ?? "Window" }
            return group.windows.enumerated().map { index, id in
                let same = names.filter { $0 == names[index] }.count
                let number = names[...index].filter { $0 == names[index] }.count
                return Tab(id: id, label: labels[id], number: same > 1 ? number : nil, front: id == group.front)
            }
        }

        var name: String { (label?.name ?? "Window") + (number.map { " \($0)" } ?? "") }
    }

    let tabs: [Tab]
    /// The distance to the window below.
    var inset: CGFloat = 4
    var named = true
    let choose: (UInt64) -> Void
    let release: (UInt64) -> Void
    @State private var hovered: UInt64?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { tab in
                Button {
                    choose(tab.id)
                } label: {
                    HStack(spacing: 5) {
                        ApplicationIcon(label: tab.label, size: named ? 14 : 20)
                        if named {
                            Text(tab.name).font(.system(size: 11, weight: tab.front ? .semibold : .regular))
                                .foregroundStyle(tab.front ? Ink.text : Ink.muted).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, named ? 6 : 0).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        tab.front ? Ink.selected : (hovered == tab.id ? Ink.hover : .clear),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? tab.id : (hovered == tab.id ? nil : hovered) }
                .contextMenu { Button("Take out of the group") { release(tab.id) } }
                .help(tab.name).accessibilityLabel(tab.name)
                .accessibilityAddTraits(tab.front ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Ink.rule, lineWidth: 0.5)
        )
        .padding(.bottom, inset)
        .accessibilityElement(children: .contain).accessibilityLabel("Window tabs")
    }
}

/// Shows the tabs of every visible group on the desktop.
@MainActor
final class WindowTabs {
    final class Panel: NSPanel {
        fileprivate var tabs: [TabStrip.Tab] = []
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    /// The first click counts, although Rektile is not the app in front.
    private final class Content: NSHostingView<TabStrip> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private(set) var panels: [UInt64: Panel] = [:]

    func update(_ controller: Controller) {
        let engine = controller.engine
        let shown = controller.isLive && engine.policy.tab_bar > 0
        let groups = shown ? engine.screens.flatMap { engine.tabGroups(on: $0.page) } : []
        guard !groups.isEmpty || !panels.isEmpty else { return }
        for (id, panel) in panels where !groups.contains(where: { $0.id == id }) {
            panel.orderOut(nil)
            panels[id] = nil
        }
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        for group in groups {
            let panel = panels[group.id] ?? makePanel()
            let tabs = TabStrip.Tab.all(in: group, labels: controller.labels)
            if panel.tabs != tabs {
                panel.tabs = tabs
                panel.contentView = Content(
                    rootView: TabStrip(tabs: tabs) { [weak controller] id in
                        controller?.perform("raise \(id)", activate: true)
                    } release: { [weak controller] id in
                        controller?.perform("group leave --window-id \(id)", activate: true)
                    })
            }
            let frame = Display.accessibilityRect(group.bar, primaryTop: top)
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            if panels[group.id] == nil {
                panels[group.id] = panel
                panel.orderFrontRegardless()
            }
        }
    }

    private func makePanel() -> Panel {
        let panel = Panel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Window tabs"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .normal
        panel.collectionBehavior = [.ignoresCycle, .fullScreenNone]
        return panel
    }
}
