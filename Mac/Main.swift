import AppKit
import SwiftUI

@main
enum RektileMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        #if DEBUG
            let arguments = CommandLine.arguments
            if arguments.count == 3 && ["--snapshot", "--showcase"].contains(arguments[1]) {
                app.finishLaunching()
                let directory = URL(fileURLWithPath: arguments[2])
                do {
                    if arguments[1] == "--snapshot" {
                        try Snapshots.write(to: directory)
                    } else {
                        try Showcase.write(to: directory)
                    }
                } catch {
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
    private var panel: TransientPanel?
    private let suggestion = RuleSuggestion()
    private let tabs = WindowTabs()
    private var terminating = false
    private var hasApplicationMenu = false
    #if REKTILE_BENCHMARK
        private var benchmark: BenchmarkScope?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let sandbox = CommandLine.arguments.contains("--preview")
            #if REKTILE_BENCHMARK
                let scope = try BenchmarkScope()
                benchmark = scope
                let manager = scope.manager
                let support = scope.scratch
            #else
                let manager = try Controller(persistent: !sandbox)
                let support = SettingsStore.support
            #endif
            manager.lockedPreview = sandbox
            controller = manager
            if !sandbox {
                do {
                    try control.start(directory: support) { [weak manager] command in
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
                guard let manager else { return }
                self?.toggle(QuickPanel.self) { QuickPanel(controller: manager) }?.present()
            }
            manager.onOverview = { [weak self, weak manager] in
                guard let manager else { return }
                self?.toggle(OverviewPanel.self) { OverviewPanel(controller: manager) }?.present()
            }
            manager.onRecentWindows = { [weak self, weak manager] modifiers in
                guard let self, let manager else { return }
                // The same key again goes on to the next window.
                if let open = self.panel as? RecentWindowsPanel, !open.borrows { return open.advance() }
                let next = self.toggle(RecentWindowsPanel.self) {
                    RecentWindowsPanel(controller: manager, modifiers: modifiers)
                }
                next?.present()
            }
            manager.onBorrow = { [weak self, weak manager] modifiers in
                guard let self, let manager else { return }
                if let open = self.panel as? RecentWindowsPanel, open.borrows { return open.advance() }
                self.panel?.orderOut(nil)
                self.toggle(RecentWindowsPanel.self) {
                    RecentWindowsPanel(controller: manager, modifiers: modifiers, borrows: true)
                }?.present()
            }
            manager.onTimeline = { [weak self, weak manager] modifiers in
                guard let self, let manager else { return }
                self.toggle(TimelinePanel.self) {
                    TimelinePanel(controller: manager, modifiers: modifiers)
                }?.present()
            }
            manager.onOpenSpace = { [weak self, weak manager] in
                guard let self, let manager else { return }
                self.panel?.orderOut(nil)
                self.toggle(SpaceFillerPanel.self) { SpaceFillerPanel(controller: manager) }?.present()
            }
            manager.onGrid = { [weak self, weak manager] in
                guard let manager else { return }
                do { try self?.toggle(GridPanel.self) { try GridPanel(controller: manager) }?.present() } catch
                {
                    manager.notify(error.localizedDescription)
                }
            }
            manager.onSuggestRule = { [weak self, weak manager] rule in
                if let manager { self?.suggestion.show(rule, for: manager) }
            }
            let subscriptions = control.subscriptions
            subscriptions.controller = manager
            manager.onBinding = { [weak subscriptions] shortcut in subscriptions?.triggered(shortcut) }
            manager.onChange = { [weak self, weak manager, weak menu, weak subscriptions] in
                menu?.refresh()
                if let manager { self?.tabs.update(manager) }
                subscriptions?.refresh()
                #if REKTILE_BENCHMARK
                    scope.readyIfSelected()
                #endif
            }
            #if REKTILE_BENCHMARK
                scope.start()
            #else
                let autoStart =
                    !sandbox && UserDefaults.standard.bool(forKey: "autoResume") && !manager.unreadableSettings
                    && !manager.hasCompetitor && manager.permissionGranted
                if autoStart { manager.start() } else { showWindow() }
            #endif
        } catch {
            #if REKTILE_BENCHMARK
                exit(78)
            #else
                let alert = NSAlert(error: error)
                alert.messageText = "Rektile couldn’t start"
                alert.runModal()
                NSApp.terminate(nil)
            #endif
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.count == 1, let url = urls.first, let controller else { return }
        Task { [weak controller] in
            do { try await controller?.receivePlacement(url) } catch {
                controller?.notify(error.localizedDescription)
            }
        }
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
        if let closing = notification.object as? NSWindow, closing === window {
            closing.contentView = nil
            window = nil
            WindowLabel.clearIcons()
            Wallpaper.release()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if controller?.recording != nil { controller?.record(nil) }
    }

    /// Closes the panel if it is open already. Otherwise returns a new one.
    private func toggle<Panel: TransientPanel>(_ kind: Panel.Type, make: () throws -> Panel?) rethrows -> Panel?
    {
        let open = panel
        panel = nil
        open?.orderOut(nil)
        if open is Panel { return nil }
        installApplicationMenu()
        guard let next = try make() else { return nil }
        next.onDismiss = { [weak self, weak next] in
            if self?.panel === next { self?.panel = nil }
            WindowLabel.releaseIcons()
        }
        panel = next
        return next
    }

    private func showWindow() {
        guard let controller else { return }
        installApplicationMenu()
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
            panel.setFrameAutosaveName("RektileWorkspace")
            window = panel
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Only a visible window needs this menu, for its keyboard commands.
    /// Building it at launch would cost 0.7 MiB for as long as the app runs.
    private func installApplicationMenu() {
        guard !hasApplicationMenu else { return }
        hasApplicationMenu = true
        let bar = NSMenu()
        let main = NSMenu()
        let settings = main.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        main.addItem(.separator())
        main.addItem(
            withTitle: "Quit Rektile", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
