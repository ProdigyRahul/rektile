import AppKit
import SwiftUI

@main
enum RaktileMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        #if DEBUG
            if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--snapshot" {
                app.finishLaunching()
                do { try Snapshots.write(to: URL(fileURLWithPath: CommandLine.arguments[2])) } catch {
                    print(error)
                    exit(1)
                }
                return
            }
        #endif
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// In preview only, let the user practice shortcuts inside the app without
/// registering them globally or asking for system privileges.
@MainActor
final class ControlWindow: NSWindow {
    weak var controller: Controller?

    override func keyDown(with event: NSEvent) {
        if !(firstResponder is NSTextView) && controller?.handleLocalKey(event) == true { return }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let controller, controller.recording == nil else {
            return super.performKeyEquivalent(with: event)
        }
        if !(firstResponder is NSTextView) && controller.handleLocalKey(event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let control = ControlServer()
    private var controller: Controller?
    private var window: ControlWindow?
    private var menu: StatusMenu?
    private var quickPanel: QuickPanel?
    private var terminating = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let sandbox = CommandLine.arguments.contains("--preview")
            let manager = try Controller(persistent: !sandbox)
            manager.lockedPreview = sandbox
            controller = manager
            if !sandbox {
                do {
                    try control.start(directory: SettingsStore.support) { [weak manager] command in
                        manager?.reply(to: command) ?? #"{"ok":false}"#
                    }
                } catch {
                    if let id = Bundle.main.bundleIdentifier,
                        let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(
                            where: {
                                $0.processIdentifier != getpid()
                            })
                    {
                        other.activate(options: [])
                        NSApp.terminate(nil)
                        return
                    }
                    manager.notify("CLI unavailable. " + error.localizedDescription)
                }
            }
            let menu = StatusMenu(manager: manager)
            self.menu = menu
            manager.onShow = { [weak self] in self?.showWindow() }
            manager.onPalette = { [weak self, weak manager] in
                guard let self, let manager else { return }
                if self.quickPanel?.isVisible == true {
                    self.quickPanel?.orderOut(nil)
                    return
                }
                let panel = QuickPanel(controller: manager)
                self.quickPanel = panel
                panel.present()
            }
            let subscriptions = control.subscriptions
            subscriptions.controller = manager
            manager.onBinding = { [weak subscriptions] shortcut in subscriptions?.triggered(shortcut) }
            manager.onChange = { [weak menu, weak subscriptions] in
                menu?.refresh()
                subscriptions?.refresh()
            }
            installApplicationMenu()
            let autoStart =
                !sandbox && UserDefaults.standard.bool(forKey: "autoResume") && !manager.unreadableSettings
                && !manager.hasCompetitor && manager.permissionGranted
            if autoStart { manager.start() } else { showWindow() }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Raktile couldn’t start"
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !terminating else { return .terminateLater }
        guard let controller else { return .terminateNow }
        terminating = true
        control.stop()
        Task {
            await controller.shutDown()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func windowWillClose(_ notification: Notification) {
        if controller?.recording != nil { controller?.record(nil) }
        controller?.flush()
    }

    func windowDidResignKey(_ notification: Notification) {
        if controller?.recording != nil { controller?.record(nil) }
    }

    private func showWindow() {
        guard let controller else { return }
        if window == nil {
            let view = NSHostingView(rootView: RootView(controller: controller))
            view.sizingOptions = []
            let panel = ControlWindow(
                contentRect: CGRect(x: 0, y: 0, width: 1120, height: 630),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            panel.controller = controller
            panel.delegate = self
            panel.isReleasedWhenClosed = false
            panel.title = BuildInfo.name
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.minSize = NSSize(width: 1000, height: 576)
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            panel.contentView = view
            panel.center()
            panel.setFrameAutosaveName("RaktileWorkspace")
            window = panel
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func installApplicationMenu() {
        let bar = NSMenu()
        let main = NSMenu()
        let settings = main.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        main.addItem(.separator())
        main.addItem(
            withTitle: "Quit Raktile", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appMenu = NSMenuItem()
        appMenu.submenu = main
        bar.addItem(appMenu)
        let edit = NSMenu(title: "Edit")
        for (title, selector, key) in [
            ("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
            ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
        ] { edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key) }
        let editMenu = NSMenuItem()
        editMenu.submenu = edit
        bar.addItem(editMenu)
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let windowItem = NSMenuItem()
        windowItem.submenu = window
        bar.addItem(windowItem)
        NSApp.mainMenu = bar
    }

    @objc private func openSettings() {
        controller?.openSettings(.general)
        showWindow()
    }
}
