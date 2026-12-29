import AppKit

@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let status: NSStatusItem

    /// AppKit's saved position wins. On a crowded notched display the
    /// default leftmost slot can land underneath the camera housing.
    static func registerInitialPosition(rightWidth: CGFloat?, defaults: UserDefaults) {
        guard let rightWidth, rightWidth >= 200 else { return }
        defaults.register(defaults: ["NSStatusItem Preferred Position Item-0": min(310, rightWidth / 2)])
    }
    private let manager: Controller
    let menu = NSMenu()
    private var displayedTitle: String?
    private var displayedTip: String?

    init(manager: Controller) {
        self.manager = manager
        Self.registerInitialPosition(
            rightWidth: NSScreen.screens.first?.auxiliaryTopRightArea?.width, defaults: .standard)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        let mark = NSImage(size: NSSize(width: 17, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            for rect in [
                NSRect(x: 0, y: 1, width: 8, height: 14),
                NSRect(x: 10, y: 1, width: 7, height: 6),
                NSRect(x: 10, y: 9, width: 7, height: 6),
            ] { NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5).fill() }
            return true
        }
        mark.isTemplate = true
        status.button?.image = mark
        status.button?.imagePosition = .imageLeading
        status.button?.setAccessibilityLabel("Rektile")
        menu.delegate = self
        status.menu = menu
        refresh()
    }

    func refresh() {
        let label = manager.bindingMode == "main" ? manager.workspaceKey : manager.bindingMode.capitalized
        let title = manager.isLive ? " " + String(label.prefix(12)) : ""
        let tip = manager.isLive ? "Rektile • \(manager.windowName)" : "Rektile"
        if displayedTitle != title {
            status.button?.title = title
            displayedTitle = title
        }
        if displayedTip != tip {
            status.button?.toolTip = tip
            displayedTip = tip
        }
    }

    /// Items are rebuilt for every opening. Release them once the chosen
    /// action has been sent instead of keeping them until the next one.
    func menuDidClose(_ menu: NSMenu) {
        perform(#selector(clear), with: nil, afterDelay: 1)
    }

    @objc private func clear() { menu.removeAllItems() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(clear), object: nil)
        menu.removeAllItems()
        menu.addItem(withTitle: BuildInfo.label, action: nil, keyEquivalent: "")
        manager.checkSecureInput()
        if let secure = manager.secureInput {
            let notice = item(
                "Secure Input is pausing some shortcuts", "shortcuts", symbol: "exclamationmark.circle",
                in: menu)
            if #available(macOS 14.4, *), let app = secure.app { notice.subtitle = "macOS reports \(app)" }
            menu.addItem(.separator())
        }
        item("Quick actions…", "palette", symbol: "magnifyingglass", in: menu)
        item("All workspaces…", "overview", symbol: "square.grid.2x2", in: menu)
        item("Recent windows…", "recent-windows", symbol: "clock.arrow.circlepath", in: menu)
        if manager.engine.selected != 0 {
            item("Grid overlay…", "grid-overlay", symbol: "square.grid.3x3", in: menu)
        }
        item("Show Rektile", "show", symbol: "macwindow", in: menu)
        if !manager.blockedApps.isEmpty {
            item("Some apps can’t be arranged…", "access", symbol: "lock", in: menu)
        }
        if manager.isLive {
            item("Pause and restore windows", "pause", symbol: "pause", in: menu)
        } else if manager.persistent {
            item(manager.mode == .paused ? "Resume tiling" : "Start tiling", "start", symbol: "play", in: menu)
        }
        menu.addItem(.separator())
        if manager.bindingMode != "main" {
            item("Leave \(manager.bindingMode) mode", "mode main", symbol: "escape", in: menu)
        }
        let desks = NSMenu()
        for page in manager.engine.pages {
            item(
                manager.workspaceTitle(page), "workspace -- \(manager.engine.key(page))",
                checked: page == manager.engine.page,
                in: desks)
        }
        submenu(manager.windowName, symbol: "rectangle.3.group", items: desks, in: menu)
        if manager.engine.selected != 0 {
            for (title, verb) in [
                ("Send window", "move-node-to-workspace"),
                ("Move and follow", "move-node-to-workspace --focus-follows-window"),
                ("Move all app windows", "move-app-to-workspace"),
                ("Move app and follow", "move-app-to-workspace --focus-follows-window"),
            ] {
                let options = NSMenu()
                for page in manager.engine.pages
                where page != manager.engine.page || verb.hasPrefix("move-app-to-workspace") {
                    item(manager.workspaceTitle(page), verb + " -- " + manager.engine.key(page), in: options)
                }
                submenu(
                    title,
                    symbol: verb.hasPrefix("move-app-to-workspace")
                        ? "macwindow.on.rectangle" : "arrow.right.square",
                    items: options, in: menu)
            }
        }
        let layouts = NSMenu()
        for layout in Arrangement.allCases {
            item(
                layout.title, "layout \(layout.name)", checked: manager.engine.arrangement == layout,
                in: layouts)
        }
        submenu("Layout", symbol: "rectangle.split.2x1", items: layouts, in: menu)
        if manager.engine.selected != 0 {
            item(
                manager.engine.selectedTile?.floating == true ? "Tile window" : "Float window",
                "float", symbol: "square.on.square", in: menu)
            item(
                manager.engine.workspace.zoomed == 0 ? "Zoom window" : "Restore size",
                "zoom", symbol: "arrow.up.left.and.arrow.down.right", in: menu)
        }
        if manager.history.canUndo {
            item("Undo", "undo", symbol: "arrow.uturn.backward", in: menu)
            item("Earlier arrangements…", "timeline", symbol: "clock", in: menu)
        }
        menu.addItem(.separator())
        item("Shortcuts…", "shortcuts", symbol: "keyboard", in: menu)
        item("Settings…", "settings", symbol: "gearshape", in: menu)
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit Rektile", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func submenu(_ title: String, symbol: String, items: NSMenu, in menu: NSMenu) {
        let entry = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
        entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        entry.submenu = items
    }

    @discardableResult private func item(
        _ title: String, _ command: String, symbol: String? = nil, checked: Bool = false, in menu: NSMenu
    ) -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: #selector(choose(_:)), keyEquivalent: "")
        entry.target = self
        entry.representedObject = command
        if let symbol { entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        entry.state = checked ? .on : .off
        return entry
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let action = sender.representedObject as? String else { return }
        switch action {
        case "settings", "shortcuts":
            manager.openSettings(action == "settings" ? .general : .shortcuts)
            manager.onShow?()
        case "access":
            manager.section = .workspace
            manager.onShow?()
        case "start":
            if !manager.hasCompetitor && manager.permissionGranted {
                manager.start()
            } else {
                manager.section = .workspace
                manager.onShow?()
                if !manager.hasCompetitor {
                    manager.start()
                } else {
                    manager.notify("Pause the other tiling app before starting Rektile.")
                }
            }
        default: manager.perform(action, activate: true)
        }
    }
}
