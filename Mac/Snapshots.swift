#if DEBUG
    import AppKit
    import SwiftUI

    /// Exercise the real SwiftUI view hierarchy in an invisible AppKit window.
    /// This path never starts observers, requests trust or reads user settings.
    @MainActor
    enum Snapshots {
        static func write(to directory: URL) throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let controller = try Controller(persistent: false)
            let window = makeWindow(for: controller)
            defer { window.close() }
            func render(
                _ name: String, dark: Bool = false, width: Int = 1120, height: Int = 630,
                panel: NSPanel? = nil
            ) throws {
                let rep = try capture(panel ?? window, dark: dark, width: width, height: height)
                try save(rep, to: directory.appendingPathComponent(name + ".png"))
            }
            try render("workspace")
            let editor = NSPanel(
                contentRect: CGRect(x: 0, y: 0, width: 610, height: 510),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            editor.contentView = NSHostingView(
                rootView: PlanEditor(
                    controller: controller,
                    draft: try controller.captureLayout(name: "Writing")))
            editor.alphaValue = 0
            editor.isReleasedWhenClosed = false
            editor.orderFront(nil)
            try render("layout-editor", width: 610, height: 510, panel: editor)
            func renderOptions(_ name: String, dark: Bool = false) throws {
                let options = NSHostingView(
                    rootView: SnapOptionsView(controller: controller, draft: controller.input.snapping))
                editor.contentView = options
                editor.setContentSize(options.fittingSize)
                try render(
                    name, dark: dark, width: Int(options.fittingSize.width),
                    height: Int(options.fittingSize.height), panel: editor)
            }
            try renderOptions("snapping-options")
            try render("workspace-dark", dark: true)
            let panel = QuickPanel(controller: controller)
            panel.alphaValue = 0
            panel.orderFront(nil)
            try render("quick-actions", width: 530, height: 394, panel: panel)
            panel.close()
            for dark in [false, true] {
                let overview = OverviewPanel(controller: controller)
                overview.alphaValue = 0
                overview.orderFront(nil)
                let size = overview.frame.size
                try render(
                    dark ? "overview-dark" : "overview", dark: dark, width: Int(size.width),
                    height: Int(size.height), panel: overview)
                overview.close()
            }
            for dark in [false, true] {
                let recent = RecentWindowsPanel(controller: controller, modifiers: [])
                recent.alphaValue = 0
                recent.orderFront(nil)
                try render(
                    dark ? "recent-windows-dark" : "recent-windows", dark: dark, width: Int(recent.frame.width),
                    height: Int(recent.frame.height), panel: recent)
                recent.close()
            }
            let grid = try GridPanel(controller: controller)
            grid.alphaValue = 0
            grid.orderFront(nil)
            try render("grid-overlay", width: 960, height: 530, panel: grid)
            grid.close()
            controller.notify("Couldn’t arrange Terminal.")
            try render("message", width: 1000, height: 576)
            controller.notify("Couldn’t restore Calendar, Mail, Messages, Notes, Preview, Safari and Terminal.")
            try render("message-long", dark: true, width: 1000, height: 576)
            controller.message = nil
            controller.perform("send 2")
            controller.selectWorkspace(2)
            try render("second-workspace", dark: true)
            controller.perform("float")
            try render("floating")
            controller.resetPreview()
            let second = CGRect(x: 1600, y: -240, width: 1920, height: 1080)
            controller.displays.append(Display(id: 2, name: "Studio Display", bounds: second, usable: second))
            try controller.engine.observe(
                controller.preview.windows.seen, areas: controller.displays.map(\.workArea), active: 1)
            try render("two-displays")
            try render("two-displays-dark", dark: true, width: 1000, height: 576)
            controller.resetPreview()
            controller.openSettings(.shortcuts)
            try render("shortcuts")
            for app in ["com.apple.Safari", "com.apple.Notes"] { try controller.addAppKey(app) }
            controller.record(nil)
            if let action = controller.shortcuts.first(where: { $0.application != nil }) {
                try controller.assignSnap(action, keys: "ctrl+alt+shift+b")
            }
            try render("shortcuts-apps", width: 1000, height: 576)
            for app in ["com.apple.Safari", "com.apple.Notes"] { try controller.removeAppKey(app) }
            try controller.editSettings { $0.modifier = "alt" }
            controller.secureInput = SecureInput(app: "Terminal")
            try render("secure-input", width: 1024, height: 576)
            controller.secureInput = nil
            try controller.editSettings { $0.modifier = "ctrl+alt" }
            controller.openSettings(.snapping)
            try render("snapping", width: 1024, height: 576)
            try controller.selectProfile(.aerospace)
            controller.openSettings(.shortcuts)
            try render("aerospace-keys", dark: true, width: 1024, height: 576)
            controller.secureInput = SecureInput(app: "Terminal")
            try render("secure-input-dark", dark: true, width: 1024, height: 576)
            controller.secureInput = nil
            try controller.selectProfile(.rektile)
            controller.openSettings(.general)
            try render("general", dark: true)
            controller.openSettings(.rules)
            try render("rules")
            controller.openSettings(.general)
            try render("general-compact", width: 1024, height: 576)
            try controller.editSettings { $0.swipeFingers = 3 }
            controller.accessScope = .chosenApps
            try render("general-chosen-apps", width: 1120, height: 760)
            controller.accessScope = .allApps
            try render("general-swipes", dark: true, width: 1120, height: 760)
            try controller.editSettings { $0.swipeFingers = 0 }
            let indicator = WorkspaceIndicator()
            for (name, summary) in [
                ("indicator", WorkspaceSummary(1, in: controller)),
                ("indicator-many", WorkspaceSummary(name: "Code", apps: PreviewDesktop.labels)),
                ("indicator-empty", WorkspaceSummary(name: "Workspace 9")),
            ] {
                let panel = indicator.prepare(summary, on: PreviewDesktop.display, primaryTop: 900)
                panel.alphaValue = 0
                panel.orderFront(nil)
                let (width, height) = (Int(panel.frame.width), Int(panel.frame.height))
                try render(name, width: width, height: height, panel: panel)
                try render(name + "-dark", dark: true, width: width, height: height, panel: panel)
            }
            indicator.stop()
            for (keymap, mode) in [(Keymap.aerospace, "service"), (.omarchy, "application")] {
                let owner = try Controller(persistent: false)
                try owner.selectProfile(keymap)
                try owner.enterMode(mode)
                let hints = ModeHints(alpha: 0)
                hints.show(owner)
                guard let panel = hints.panel else { continue }
                let (width, height) = (Int(panel.frame.width), Int(panel.frame.height))
                try render("mode-" + mode, dark: keymap == .omarchy, width: width, height: height, panel: panel)
                hints.stop()
            }
            controller.openSettings(.rules)
            try render("rules-empty")
            controller.habits.apps = [
                "com.apple.Stickies": Habits.code(page: 0, floating: true) | 3,
                "com.apple.mail": Habits.code(page: 2, floating: false) | 3,
            ]
            let question = RuleSuggestion(alpha: 0)
            for dark in [false, true] {
                question.show(controller.suggestedRules[dark ? 1 : 0], for: controller)
                guard let panel = question.panel else { break }
                try render(
                    dark ? "rule-question-dark" : "rule-question", dark: dark, width: Int(panel.frame.width),
                    height: Int(panel.frame.height), panel: panel)
            }
            question.stop()
            try render("rules-suggested", dark: true)
            try controller.editSettings { config in
                config.rules = [
                    AppRule(bundleID: "com.apple.Safari", behavior: .tile, workspace: 2),
                    AppRule(bundleID: "com.apple.Preview", behavior: .float, workspace: nil),
                    AppRule(
                        bundleID: "com.apple.calculator", behavior: .ignore, workspace: nil, shortcuts: false),
                ]
            }
            try render("rules-filled")
            controller.selectWorkspace(1)
            controller.mode = .waiting
            for (pane, name) in [
                (AccessPane.accessibility, "access"), (.deviceControl, "access-27"),
                (.protectionOverride, "access-27.3"),
            ] {
                controller.access.pane = pane
                try render(name, width: 1000, height: 576)
            }
            try render("access-27.3-dark", dark: true)
            controller.mode = .live
            controller.accessScope = .chosenApps
            controller.blockedApps = ["Calendar", "Mail", "Notes", "Safari", "Music"].enumerated().map {
                ApplicationInfo(
                    pid: pid_t($0.offset), name: $0.element, bundleID: "example.\($0.element)", launched: 0,
                    hidden: false)
            }
            try render("access-chosen-apps", width: 1000, height: 576)
            try render("access-chosen-apps-dark", dark: true)
            controller.mode = .preview
            controller.blockedApps = []
            controller.selectWorkspace(6)
            try render("empty")
            controller.selectWorkspace(1)
            controller.changePreviewCount(1)
            controller.perform("layout grid")
            try render("grid", dark: true, width: 1024, height: 576)
            controller.perform("layout center")
            try render("center", width: 1000, height: 576)
            controller.perform("layout accordion")
            try render("accordion")
            controller.perform("layout tall")
            let tiles = controller.engine.visibleTiles.map(\.id)
            controller.perform("group with \(tiles[2]) --window-id \(tiles[1])")
            for dark in [false, true] { try render(dark ? "tabs-dark" : "tabs", dark: dark) }
            let overview = OverviewPanel(controller: controller)
            overview.alphaValue = 0
            overview.orderFront(nil)
            let size = overview.frame.size
            try render("tabs-overview", width: Int(size.width), height: Int(size.height), panel: overview)
            overview.close()
            controller.perform("group leave")
            for action in ["layout wide", "swap right", "layout columns", "float", "layout grid"] {
                controller.perform(action)
            }
            for dark in [false, true] {
                let timeline = TimelinePanel(controller: controller, modifiers: [])
                timeline.model.move(-2)
                timeline.alphaValue = 0
                timeline.orderFront(nil)
                try render(
                    dark ? "timeline-dark" : "timeline", dark: dark, width: Int(timeline.frame.width),
                    height: Int(timeline.frame.height), panel: timeline)
                timeline.close()
            }
            controller.selectWorkspace(2)
            controller.perform("borrow \(tiles[0])")
            try render("borrowed", dark: true)
            controller.resetPreview()
            try controller.selectProfile(.omarchy)
            try render("omarchy")
            controller.openSettings(.shortcuts)
            try render("omarchy-keys-chosen-apps", width: 1024, height: 576)
            controller.accessScope = .allApps
            controller.section = .workspace
            controller.perform("group join right")
            try render("group", dark: true, width: 1024, height: 576)
            controller.perform("scratchpad move")
            controller.perform("scratchpad toggle")
            try render("scratchpad")
            try controller.selectProfile(.rectangle)
            controller.perform("snap tile-all")
            try render("rectangle", width: 1024, height: 576)
            try renderOptions("snapping-options-dark", dark: true)
            editor.close()
            while controller.engine.visibleTiles.count < 6 { controller.changePreviewCount(1) }
            controller.perform("snap left-half")
            for dark in [false, true] {
                guard let filler = SpaceFillerPanel(controller: controller) else { break }
                filler.alphaValue = 0
                filler.orderFront(nil)
                try render(
                    dark ? "fill-space-dark" : "fill-space", dark: dark, width: Int(filler.frame.width),
                    height: Int(filler.frame.height), panel: filler)
                filler.close()
            }
            controller.resetPreview()
        }

        static func makeWindow(for controller: Controller) -> NSWindow {
            // The pictures must not depend on the settings of this Mac.
            UserDefaults.standard.setVolatileDomain(
                ["AppleShowScrollBars": "WhenScrolling"], forName: UserDefaults.argumentDomain)
            let view = NSHostingView(rootView: RootView(controller: controller))
            view.sizingOptions = []
            let window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 1120, height: 630),
                styleMask: [.titled, .resizable, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.contentView = view
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.orderFront(nil)
            return window
        }

        static func capture(
            _ window: NSWindow, dark: Bool, width: Int, height: Int
        ) throws -> NSBitmapImageRep {
            guard let view = window.contentView else { throw SettingsError("Missing content view.") }
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.setFrame(CGRect(x: 0, y: 0, width: width, height: height), display: true)
            view.frame = CGRect(x: 0, y: 0, width: width, height: height)
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.36))
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            guard
                let rep = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: width * 2, pixelsHigh: height * 2,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            else { throw SettingsError("Cannot create preview bitmap.") }
            rep.size = view.bounds.size
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep
        }

        static func save(_ rep: NSBitmapImageRep, to url: URL) throws {
            guard let png = rep.representation(using: .png, properties: [:]) else {
                throw SettingsError("Cannot encode preview.")
            }
            try png.write(to: url)
        }
    }
#endif
