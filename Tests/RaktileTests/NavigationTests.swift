import AppKit
import Carbon.HIToolbox
import Testing

@testable import Raktile

/// Exercise physical ANSI key positions through the same AppKit resolver as
/// the interactive preview. No event is posted to macOS or another process.
@MainActor
private final class NavigationSession {
    let app: Controller
    let profile: AeroProfile
    private(set) var hits = Set<String>()
    private let panel: ControlWindow

    init(_ profile: AeroProfile) throws {
        self.profile = profile
        _ = NSApplication.shared
        app = try Controller(persistent: false)
        try app.useProfile(InputProfile(keymap: .personal), imported: profile, save: false)
        panel = ControlWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1120, height: 630),
            styleMask: [.titled], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.controller = app
        app.onBinding = { [weak self] binding in self?.hits.insert(binding.id) }
    }

    func close() { panel.close() }

    func press(_ keys: String, mode: String = "main") throws {
        try #require(app.bindingMode == mode)
        let binding = try #require(profile.shortcuts.first { $0.mode == mode && $0.keys == keys })
        let chord = try #require(Chord(keys, modal: mode != "main"))
        var flags: NSEvent.ModifierFlags = []
        for part in keys.split(separator: "+").dropLast() {
            switch part {
            case "ctrl": flags.insert(.control)
            case "shift": flags.insert(.shift)
            case "cmd": flags.insert(.command)
            case "alt": flags.insert(.option)
            default: throw EngineError.invalidState
            }
        }
        let digits = [
            kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
            kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
        ]
        let key = String(keys.split(separator: "+").last ?? "")
        let positions: [String: Int] = [
            "h": kVK_ANSI_H, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L,
            "r": kVK_ANSI_R, "b": kVK_ANSI_B, "f": kVK_ANSI_F, "c": kVK_ANSI_C, "m": kVK_ANSI_M,
            "slash": kVK_ANSI_Slash, "comma": kVK_ANSI_Comma, "semicolon": kVK_ANSI_Semicolon,
            "minus": kVK_ANSI_Minus, "equal": kVK_ANSI_Equal, "tab": kVK_Tab, "space": kVK_Space,
            "backspace": kVK_Delete, "escape": kVK_Escape, "return": kVK_Return,
        ]
        let physical = try #require(
            Int(key).flatMap { digits.indices.contains($0) ? digits[$0] : nil } ?? positions[key])
        try #require(UInt32(physical) == chord.code)
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false,
                keyCode: UInt16(physical)))
        hits.remove(binding.id)
        try #require(panel.performKeyEquivalent(with: event))
        try #require(hits.contains(binding.id))
    }

    func prepare(source: String, target: String, floating: Bool, displays: [Display]) throws {
        let sourcePage = UInt64(try #require(profile.names.firstIndex(of: source)) + 1)
        let targetPage = UInt64(try #require(profile.names.firstIndex(of: target)) + 1)
        var engine = Engine()
        engine.configure(profile)
        engine.assign(displays, pins: profile.pins)
        var windows: [ObservedWindow] = []
        for id: UInt64 in 1...3 {
            var window = ObservedWindow()
            window.id = id
            window.app = UInt32(id)
            window.frame = Frame(x: 30, y: 48, w: 530, h: 400)
            window.route = id == 3 ? targetPage : sourcePage
            window.floating = floating && id == 1
            windows.append(window)
        }
        try engine.observe(windows, areas: displays.sortedForTiling.map(\.workArea))
        try engine.execute("workspace -- " + source)
        try engine.execute("raise 1")
        app.engine = engine
        app.displays = displays
        app.history = History()
    }

    func prepareSplit(vertical: Bool = false) throws {
        try prepare(source: "1", target: "1", floating: false, displays: [PreviewDesktop.display])
        try app.engine.execute("raise 2")
        try app.engine.execute(vertical ? "layout v_tiles" : "layout h_tiles")
        try #require(app.engine.visibleTiles.count == 3)
    }

    func service(_ key: String) throws {
        try press("alt+shift+semicolon")
        try press(key, mode: "service")
        try #require(app.bindingMode == "main")
    }

    func assertLocation(_ id: UInt64, _ name: String, focused: Bool? = nil) throws {
        let engine = app.engine
        let tile = try #require(engine.tiles.first { $0.id == id })
        try #require(engine.key(tile.page) == name)
        try #require(engine.tiles.filter { $0.id == id }.count == 1)
        if let screen = engine.screens.first(where: { $0.page == tile.page }) {
            try #require(screen.area.rect.contains(tile.frame.rect))
        }
        if let focused {
            try #require((engine.selected == id) == focused)
            if focused {
                try #require(app.workspaceKey == name && !tile.state.concealed && !tile.sleeping)
            }
        }
    }
}

@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["RAKTILE_VERIFY_NAVIGATION"] == "1"))
struct NavigationTests {
    private func localSession() throws -> NavigationSession {
        let profile = try AeroProfile.read(AeroProfile.personalURL())
        let suite = try NavigationSession(profile)
        try #require(profile.warnings.isEmpty)
        return suite
    }

    /// One reservation at a time. The local handler checks identity only.
    /// No commands run and no keystrokes are sent to the system.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RAKTILE_CHECK_REGISTRATION"] == "1"))
    func carbonCanReserveEachBinding() throws {
        _ = NSApplication.shared
        let profile = try AeroProfile.read(AeroProfile.personalURL())
        let registry = Hotkeys()
        defer { registry.stop() }
        var checked = 0
        var received: Shortcut?
        registry.onBinding = { received = $0 }
        for shortcut in profile.shortcuts where shortcut.keys != "off" {
            received = nil
            let failed = registry.replace([shortcut])
            try #require(failed.isEmpty, "Unavailable binding in \(shortcut.mode) mode: \(shortcut.keys)")
            if checked > 0 {
                _ = try routeLocalHotkey(UInt32(checked))
                try #require(received == nil)
            }
            let status = try routeLocalHotkey(UInt32(checked + 1))
            registry.stop()
            try #require(status == noErr && received == shortcut)
            checked += 1
        }
        try #require(checked == profile.shortcuts.count)
        print("Checked \(checked) individual Carbon registrations and event routes.")
    }

    @Test func allOtherBindingsHaveTheirExpectedEffects() throws {
        let session = try localSession()
        defer { session.close() }
        let app = session.app
        try session.prepareSplit()
        try session.press("alt+h")
        try #require(app.engine.selected == 1)
        try session.press("alt+l")
        try #require(app.engine.selected == 2)
        try session.press("alt+slash")
        try #require(app.engine.arrangement == .rows)
        try session.press("alt+slash")
        try #require(app.engine.arrangement == .columns)
        try session.press("alt+comma")
        try #require(app.engine.workspace.layout == 6)
        try session.press("alt+comma")
        try #require(app.engine.workspace.layout == 7)
        try session.press("alt+slash")
        try #require(app.engine.workspace.layout == 3)
        try session.press("alt+f")
        try #require(app.engine.workspace.zoomed == 2)
        try #require(app.engine.selectedTile?.frame.rect == PreviewDesktop.display.usable)
        try session.press("alt+f")
        try #require(app.engine.workspace.zoomed == 0)
        try session.press("alt+shift+space")
        try #require(app.engine.selectedTile?.floating == true)
        try session.press("alt+shift+space")
        try #require(app.engine.selectedTile?.floating == false)
        try checkSizesAndModes(session)
        try checkDirectionsAndJoins(session)
        try checkDisplays(session)
        let omitted = session.profile.shortcuts.filter { !session.hits.contains($0.id) }
        try #require(session.hits.count == 43)
        try #require(omitted.count == 31)
        for item in omitted {
            let fields = item.keys.split(separator: "+")
            let prefix = fields.dropLast().joined(separator: "+")
            #expect(item.mode == "main")
            #expect(
                item.keys == "alt+tab"
                    || (["ctrl+cmd", "cmd", "shift+cmd"].contains(prefix) && Int(fields.last ?? "") != nil))
        }
        print("Verified \(session.hits.count) additional physical shortcuts and their resulting state.")
    }

    private func checkSizesAndModes(_ session: NavigationSession) throws {
        let app = session.app
        for (key, delta) in [("minus", -50), ("equal", 50)] {
            try session.prepareSplit()
            let before = try #require(app.engine.selectedTile?.frame.w)
            try session.press("alt+" + key)
            let after = try #require(app.engine.selectedTile?.frame.w)
            try #require(abs(after - before - Int64(delta)) <= 1)
            try session.service("b")
            try #require(app.engine.selectedTile?.frame.w == before)
        }
        for (key, delta) in [("h", -50), ("l", 50), ("j", 50), ("k", -50), ("minus", -50), ("equal", 50)] {
            let vertical = key == "j" || key == "k"
            try session.prepareSplit(vertical: vertical)
            let before = try #require(app.engine.selectedTile?.frame)
            try session.press("alt+r")
            try session.press(key, mode: "resize")
            let after = try #require(app.engine.selectedTile?.frame)
            let difference = vertical ? after.h - before.h : after.w - before.w
            try #require(abs(difference - Int64(delta)) <= 1)
            try session.press(delta > 0 ? "return" : "escape", mode: "resize")
            try #require(app.bindingMode == "main")
        }
        for key in ["escape", "return"] { try session.service(key) }
        try session.service("f")
        try #require(app.engine.selectedTile?.floating == true)
        try session.service("f")
        try #require(app.engine.selectedTile?.floating == false)
        let revision = app.revision
        try session.service("c")
        try #require(app.revision > revision && app.input.keymap == .personal && app.settingsIssue == nil)
        // Destructive actions are checked only against in-memory sample windows.
        app.resetPreview()
        try #require(app.isPreview && !app.persistent && app.engine.visibleTiles.count > 1)
        let kept = app.engine.selected
        let others = Set(app.engine.tiles.filter { $0.page != app.engine.page }.map(\.id))
        try session.service("backspace")
        try #require(app.engine.visibleTiles.map(\.id) == [kept])
        try #require(Set(app.engine.tiles.map(\.id)) == others.union([kept]))
    }

    private func checkDirectionsAndJoins(_ session: NavigationSession) throws {
        for key in ["h", "j", "k", "l"] {
            let app = session.app
            let vertical = key == "j" || key == "k"
            let positive = key == "j" || key == "l"
            let neighbor: UInt64 = positive ? 3 : 1
            try session.prepareSplit(vertical: vertical)
            let target = try #require(app.engine.tiles.first { $0.id == neighbor }?.frame.rect)
            try session.press("alt+shift+" + key)
            try #require(app.engine.selected == 2)
            try #require(app.engine.selectedTile?.frame.rect.approximatelyEquals(target) == true)
            try session.prepareSplit(vertical: vertical)
            try session.service(key)
            try #require(app.engine.groups.count == 1 && app.engine.selected == 2)
            let group = try #require(app.engine.groups.first)
            let members = Set(app.engine.tiles.filter { $0.parent == group.id }.map(\.id))
            try #require(members == [2, neighbor])
            try session.service("r")
            try #require(app.engine.groups.isEmpty && app.engine.tiles.allSatisfy { $0.parent == 0 })
        }
    }

    private func checkDisplays(_ session: NavigationSession) throws {
        let app = session.app
        let area = PreviewDesktop.display.bounds
        let home = Display(id: 1, name: "Primary", bounds: area, usable: area, builtIn: true)
        for (key, dx, dy) in [("h", -1, 0), ("l", 1, 0), ("k", 0, -1), ("j", 0, 1)] {
            let far = area.offsetBy(dx: area.width * CGFloat(dx), dy: area.height * CGFloat(dy))
            let other = Display(id: 2, name: "Secondary", bounds: far, usable: far)
            try session.prepare(source: "1", target: "4", floating: false, displays: [home, other])
            try #require(app.engine.currentScreen?.id == home.id && app.engine.workspace.pinned)
            try session.press("ctrl+alt+" + key)
            try #require(app.engine.currentScreen?.id == other.id)
            try session.press("ctrl+alt+" + key)
            try #require(app.engine.currentScreen?.id == home.id && app.engine.selected == 1)
            try session.press("ctrl+alt+shift+" + key)
            try #require(app.engine.currentScreen?.id == other.id && app.engine.selected == 1)
            try session.press("ctrl+alt+shift+" + key)
            try #require(app.engine.currentScreen?.id == home.id && app.engine.selected == 1)
        }
        try session.press("alt+shift+tab")
        try #require(app.engine.currentScreen?.id == home.id && app.workspaceKey == "1")
        try session.service("m")
        try #require(app.engine.currentScreen?.id == home.id && app.workspaceKey == "1")
        try app.engine.execute("move-node-to-workspace --focus-follows-window Free")
        try #require(!app.engine.workspace.pinned)
        try session.press("alt+shift+tab")
        try #require(app.engine.currentScreen?.id == 2 && app.workspaceKey == "Free")
        try session.service("m")
        try #require(app.engine.currentScreen?.id == home.id && app.workspaceKey == "Free")
        try #require(app.engine.selected == 1)
    }

    @Test func allDigitRoutesWithResidentsAndDisplayAssignments() throws {
        let session = try localSession()
        defer { session.close() }
        let digits = (0...9).map(String.init)
        let internalFrame = CGRect(x: 0, y: 24, width: 1600, height: 900)
        let externalFrame = CGRect(x: -1680, y: -100, width: 1680, height: 1040)
        let builtin = Display(
            id: 1, name: "Primary", bounds: internalFrame, usable: internalFrame, builtIn: true)
        let external = Display(id: 2, name: "Secondary", bounds: externalFrame, usable: externalFrame)
        var count = 0
        for screens in [[builtin], [builtin, external]] {
            for floating in [false, true] {
                for from in digits {
                    for to in digits where from != to {
                        try session.prepare(source: from, target: to, floating: floating, displays: screens)
                        let app = session.app
                        try session.press("shift+cmd+" + to)
                        try #require(app.workspaceKey == from && app.engine.selected == 2)
                        try session.assertLocation(1, to, focused: false)
                        try session.assertLocation(2, from, focused: true)
                        try session.assertLocation(3, to)
                        try session.press("cmd+" + to)
                        try session.assertLocation(1, to, focused: true)
                        try session.press("ctrl+cmd+" + from)
                        try session.assertLocation(1, from, focused: true)
                        try #require(app.engine.selectedTile?.floating == floating)
                        try session.press("alt+tab")
                        try session.assertLocation(3, to, focused: true)
                        try session.press("alt+tab")
                        try session.assertLocation(1, from, focused: true)
                        try session.press("ctrl+cmd+" + to)
                        try session.assertLocation(1, to, focused: true)
                        try session.assertLocation(2, from)
                        try session.assertLocation(3, to)
                        try session.press("ctrl+cmd+" + to)
                        try session.press("alt+tab")
                        try session.assertLocation(2, from, focused: true)
                        count += 1
                    }
                }
            }
        }
        #expect(count == 360)
        #expect(session.hits.count == 31)
        print(
            "Verified \(count) ordered workspace trips, each with silent transfer, switch, follow and backtracking."
        )
    }
}
