import AppKit
import SwiftUI

struct ActionItem: Identifiable, Equatable {
    var id: String { command }
    let command: String
    let title: String
    var detail = ""
    var shortcut = ""
    var icon = "arrow.right"
    var app: WindowLabel?
    var layout: Arrangement?
    var application: InstalledApplication?

    var searchText: String {
        [title, detail, command, shortcut, Chord.labels(shortcut).joined()].joined(separator: " ").searchKey
    }
}

/// A search works over one snapshot. Changing the query recomputes its
/// rows once. Moving the selection never reruns a string search.
@MainActor @Observable
final class ActionSearch {
    let items: [ActionItem]
    @ObservationIgnored private var index: [String]?
    var query = "" {
        didSet {
            if query != oldValue {
                selection = 0
                filtered = matches(query)
            }
        }
    }
    var selection = 0
    private(set) var filtered: [ActionItem]

    private func matches(_ raw: String) -> [ActionItem] {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).searchKey
        if key.isEmpty { return items }
        let words = key.split(whereSeparator: \.isWhitespace).map(String.init)
        let text: [String]
        if let index {
            text = index
        } else {
            text = items.map(\.searchText)
            index = text
        }
        var prefix: [ActionItem] = []
        var rest: [ActionItem] = []
        for i in items.indices {
            if text[i].hasPrefix(key) {
                prefix.append(items[i])
            } else if words.allSatisfy({ text[i].contains($0) }) {
                rest.append(items[i])
            }
        }
        prefix.append(contentsOf: rest)
        return prefix
    }

    var selected: ActionItem? {
        let list = filtered
        return list.indices.contains(selection) ? list[selection] : nil
    }

    init(_ controller: Controller) {
        let engine = controller.engine
        let labels = controller.labels
        let shortcuts = controller.currentShortcuts
        var choices: [ActionItem] = []
        choices.reserveCapacity(engine.tiles.count + shortcuts.count + controller.snapLayer.items.count + 12)
        struct Family: Hashable {
            let bundle: String
            let workspace: UInt64
        }
        var counts: [Family: Int] = [:]
        var ordinals: [Family: Int] = [:]
        let active = engine.tiles.filter { !$0.sleeping }
        let order = active.filter { $0.page == engine.page } + active.filter { $0.page != engine.page }
        for tile in order {
            guard let app = labels[tile.id] else { continue }
            counts[Family(bundle: app.bundleID, workspace: tile.page), default: 0] += 1
        }
        for tile in order {
            guard let app = labels[tile.id] else { continue }
            let family = Family(bundle: app.bundleID, workspace: tile.page)
            ordinals[family, default: 0] += 1
            let title = counts[family] == 1 ? app.name : "\(app.name) \(ordinals[family] ?? 1)"
            choices.append(
                ActionItem(
                    command: "raise \(tile.id)", title: title, detail: controller.workspaceTitle(tile.page),
                    app: app))
        }
        if controller.input.keymap == .omarchy {
            let activeApps = Set(labels.values.map(\.bundleID))
            for application in controller.installedApps where !activeApps.contains(application.bundleID) {
                let label = WindowLabel(id: 0, name: application.name, bundleID: application.bundleID, pid: 0)
                choices.append(
                    ActionItem(
                        command: "open-app " + application.bundleID, title: application.name,
                        detail: "Open app", app: label, application: application))
            }
        }
        for layout in Arrangement.allCases {
            let action = "layout \(layout.name)"
            choices.append(
                ActionItem(
                    command: action, title: layout.title, detail: "Layout",
                    shortcut: shortcuts.first(where: { $0.command == action })?.keys ?? "", layout: layout))
        }
        let actions = controller.input.includesSnapKeys ? shortcuts : shortcuts + controller.snapLayer.items
        var included = Set(choices.map(\.command))
        for item in actions {
            let action = item.command
            if action == "palette" || !included.insert(action).inserted { continue }
            if (action == "pause" && !controller.isLive) || (action == "undo" && !controller.history.canUndo)
                || (action == "redo" && !controller.history.canRedo)
            {
                continue
            }
            if action.hasSuffix("-screen") && engine.screens.count < 2 { continue }
            if engine.selected == 0 && ["Move", "Focus"].contains(item.group) { continue }
            if engine.selected == 0 && ["pin", "scratchpad move"].contains(action) { continue }
            if action == "scratchpad toggle" && !engine.tiles.contains(where: { $0.state.layer >= 2 }) {
                continue
            }
            var title = item.title
            if controller.aero == nil, let n = UInt64(action.split(separator: " ").last ?? ""),
                (1...9).contains(n)
            {
                let name = controller.workspaceTitle(n)
                title = action.hasPrefix("send") ? "Send to \(name)" : name
            }
            let icon: String
            switch item.group {
            case "Focus": icon = "scope"
            case "Move": icon = "arrow.up.and.down.and.arrow.left.and.right"
            case "Workspaces": icon = "rectangle.3.group"
            case "Layout": icon = "rectangle.split.2x1"
            default: icon = "macwindow"
            }
            choices.append(ActionItem(command: action, title: title, shortcut: item.keys, icon: icon))
        }
        choices.append(
            ActionItem(command: "new-placement", title: "Create window placement", icon: "plus.rectangle"))
        choices.append(
            ActionItem(command: "capture-layout", title: "Save current layout", icon: "rectangle.3.group"))
        choices.append(ActionItem(command: "settings", title: "Settings", icon: "gearshape"))
        items = choices
        filtered = choices
    }

    func advance(_ step: Int) {
        let n = filtered.count
        guard n > 0 else { return }
        selection = (selection + step + n) % n
    }
}

extension String {
    fileprivate var searchKey: String {
        if utf8.allSatisfy({ $0 < 128 }) { return lowercased() }
        return folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }
}

struct QuickActions: View {
    @Bindable var search: ActionSearch
    let choose: (ActionItem?) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        let results = search.filtered
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
                TextField("Find a window, layout or command", text: $search.query)
                    .textFieldStyle(.plain).focused($focused)
                    .onSubmit { choose(search.selected) }
                Button {
                    choose(nil)
                } label: {
                    Keycaps(keys: "escape")
                }
                .buttonStyle(.plain).accessibilityLabel("Close quick actions")
            }
            .font(.system(size: 16)).padding(.horizontal, 18).frame(height: 56)
            Hairline()
            if results.isEmpty {
                Text("No matching windows or commands").foregroundStyle(Ink.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                Button {
                                    choose(item)
                                } label: {
                                    HStack(spacing: 10) {
                                        if let app = item.app {
                                            ApplicationIcon(label: app, size: 26)
                                        } else if let layout = item.layout {
                                            LayoutGlyph(layout: layout).foregroundStyle(Ink.muted)
                                                .frame(width: 18, height: 14).frame(width: 26)
                                        } else {
                                            Image(systemName: item.icon).frame(width: 26).foregroundStyle(
                                                Ink.muted)
                                        }
                                        Text(item.title).lineLimit(1)
                                        Spacer()
                                        if !item.detail.isEmpty {
                                            Text(item.detail).foregroundStyle(Ink.muted).lineLimit(1)
                                        }
                                        if !item.shortcut.isEmpty && item.shortcut != "off" {
                                            Keycaps(keys: item.shortcut)
                                        }
                                    }
                                    .padding(.horizontal, 10).frame(height: 38)
                                }
                                .buttonStyle(QuietButton(selected: index == search.selection, radius: 9))
                                .id(index)
                                .accessibilityAddTraits(index == search.selection ? .isSelected : [])
                            }
                        }.padding(9)
                    }
                    .onChange(of: search.selection) { _, selected in reader.scrollTo(selected) }
                    .onChange(of: search.query) { _, _ in reader.scrollTo(0, anchor: .top) }
                }
            }
        }
        .font(.system(size: 13.5)).foregroundStyle(Ink.text)
        .frame(width: 530, height: 394)
        .background(Ink.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onAppear { focused = true }
    }
}

@MainActor
final class QuickPanel: NSPanel {
    private let search: ActionSearch
    private weak var manager: Controller?
    var onDismiss: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(controller: Controller) {
        search = ActionSearch(controller)
        manager = controller
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 530, height: 394),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Quick actions"
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        hasShadow = true
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        contentView = NSHostingView(
            rootView: QuickActions(search: search) { [weak self] item in
                self?.choose(item)
            })
    }

    func present() {
        let screen =
            NSScreen.screens.first {
                let number = $0.deviceDescription[.init("NSScreenNumber")] as? NSNumber
                return number?.uint64Value == manager?.currentDisplay?.id
            } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            setFrameOrigin(
                NSPoint(x: area.midX - frame.width / 2, y: area.minY + (area.height - frame.height) * 0.64))
        }
        makeKeyAndOrderFront(nil)
    }

    override func orderOut(_ sender: Any?) {
        let dismiss = onDismiss
        onDismiss = nil
        super.orderOut(sender)
        dismiss?()
    }

    override func resignKey() {
        super.resignKey()
        if isVisible { orderOut(nil) }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && event.modifierFlags.intersection([.control, .command, .option]).isEmpty {
            switch event.keyCode {
            case 126:
                search.advance(-1)
                return
            case 125:
                search.advance(1)
                return
            case 36, 76:
                choose(search.selected)
                return
            case 53:
                orderOut(nil)
                return
            default: break
            }
        }
        super.sendEvent(event)
    }

    private func choose(_ item: ActionItem?) {
        orderOut(nil)
        guard let item, let manager else { return }
        if let application = item.application {
            manager.launchSelection(application)
        } else if item.command == "settings" {
            manager.openSettings(.general)
            manager.onShow?()
        } else if let binding = manager.currentShortcuts.first(where: { $0.command == item.command }) {
            manager.trigger(binding, activate: true)
        } else {
            manager.perform(item.command, activate: true)
        }
    }
}
