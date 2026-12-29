import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing

@testable import Rektile

/// One at a time, because a panel closes when another one takes the keyboard.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["REKTILE_UI_TEST"] == "1"), .serialized)
@MainActor
struct QuickPanelTests {
    @Test func navigatingAndChoosingAnAction() throws {
        _ = NSApplication.shared
        let manager = try Controller(persistent: false)
        let panel = QuickPanel(controller: manager)
        defer { panel.close() }
        // Exercise the panel's own native event handler in isolation.
        // No event is posted to the operating system or any other app.
        func key(_ code: UInt16) throws {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: panel.windowNumber,
                    context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                    keyCode: code))
            panel.sendEvent(event)
        }
        #expect(manager.engine.selected == 1)
        try key(125)
        try key(36)
        #expect(manager.engine.selected == 2)
        try key(126)
        try key(76)
        #expect(manager.engine.selected == 1)
        try key(125)
        try key(53)
        #expect(manager.engine.selected == 1)
    }

    @Test func previewWindowHonorsTheCurrentBinding() throws {
        _ = NSApplication.shared
        let manager = try Controller(persistent: false)
        let window = ControlWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 630),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.controller = manager
        defer { window.close() }
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.control, .option], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "l",
                charactersIgnoringModifiers: "l", isARepeat: false, keyCode: 37))
        #expect(window.performKeyEquivalent(with: event))
        #expect(manager.engine.selected == 2)
        try manager.editSettings { $0.bindings = [.init(command: "focus right", keys: "off")] }
        manager.perform("raise 1")
        _ = window.performKeyEquivalent(with: event)
        #expect(manager.engine.selected == 1)
    }

    /// The white title of a dark pop-up button cannot be read on a light one.
    @Test func popUpsFollowTheAppearance() async throws {
        let app = NSApplication.shared
        defer { app.appearance = nil }
        let manager = try Controller(persistent: false)
        try manager.selectProfile(.aerospace)
        app.appearance = NSAppearance(named: .darkAqua)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 630), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: RootView(controller: manager))
        window.alphaValue = 0
        window.orderFront(nil)
        defer { window.close() }
        func names(_ view: NSView) -> [NSAppearance.Name] {
            let own = (view as? NSPopUpButton).map { [$0.effectiveAppearance.name] } ?? []
            return own + view.subviews.flatMap(names)
        }
        for page in [Controller.SettingsTab?.none, .shortcuts, .snapping, .general] {
            if let page { manager.openSettings(page) }
            for name in [NSAppearance.Name.darkAqua, .aqua] {
                app.appearance = NSAppearance(named: name)
                let view = try #require(window.contentView)
                var follows: Bool { !names(view).isEmpty && names(view).allSatisfy { $0 == name } }
                for _ in 0..<500 where !follows { try await Task.sleep(for: .milliseconds(20)) }
                #expect(follows)
            }
        }
    }
}

/// Create a Carbon notification addressed only to the test application's
/// event target. This never posts keyboard input to the system.
@MainActor
func routeLocalHotkey(_ token: UInt32) throws -> OSStatus {
    var ref: EventRef?
    let status = CreateEvent(
        nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
        GetCurrentEventTime(), EventAttributes(kEventAttributeNone), &ref)
    try #require(status == noErr)
    let event = try #require(ref)
    defer { ReleaseEvent(event) }
    var id = EventHotKeyID(signature: 0x524B_544C, id: token)
    let set = SetEventParameter(
        event, EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id)
    try #require(set == noErr)
    return SendEventToEventTarget(event, GetApplicationEventTarget())
}

extension QuickPanelTests {
    @Test func statusItemPositionRespectsUserChoice() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "NSStatusItem Preferred Position Item-0"
        let original = defaults.double(forKey: key)
        StatusMenu.registerInitialPosition(rightWidth: nil, defaults: defaults)
        #expect(defaults.double(forKey: key) == original)
        StatusMenu.registerInitialPosition(rightWidth: 772, defaults: defaults)
        #expect(defaults.double(forKey: key) == 310)
        defaults.set(150.0, forKey: key)
        StatusMenu.registerInitialPosition(rightWidth: 500, defaults: defaults)
        #expect(defaults.double(forKey: key) == 150)
    }

    @Test func menuItemsAreReleasedAfterClosingButNotWhileReopened() async throws {
        _ = NSApplication.shared
        let status = StatusMenu(manager: try Controller(persistent: false))
        status.status.isVisible = false
        status.menuNeedsUpdate(status.menu)
        let count = status.menu.numberOfItems
        #expect(count > 5)
        status.menuDidClose(status.menu)
        // The chosen action is still being sent at this point.
        #expect(status.menu.numberOfItems == count)
        status.menuNeedsUpdate(status.menu)
        try await Task.sleep(for: .milliseconds(1200))
        #expect(status.menu.numberOfItems == count)
        status.menuDidClose(status.menu)
        for _ in 0..<500 where status.menu.numberOfItems > 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(status.menu.numberOfItems == 0)
    }

    @Test func menuNamesTheSecureInputStateOnlyWhileItLasts() throws {
        _ = NSApplication.shared
        var held = true
        var desktop = DesktopSource(registersGlobalKeys: true)
        desktop.secureInput = { held ? SecureInput(app: "Terminal") : nil }
        let manager = try Controller(persistent: false, desktop: desktop)
        try manager.selectProfile(.aerospace)
        let status = StatusMenu(manager: manager)
        status.status.isVisible = false
        // Only the state is read. No shortcut is registered here.
        manager.mode = .live
        defer { manager.mode = .preview }
        status.menuNeedsUpdate(status.menu)
        let notice = try #require(status.menu.items.first { $0.title.contains("Secure Input") })
        #expect(notice.isEnabled && notice.representedObject as? String == "shortcuts")
        if #available(macOS 14.4, *) { #expect(notice.subtitle == "macOS reports Terminal") }
        held = false
        status.menuNeedsUpdate(status.menu)
        #expect(!status.menu.items.contains { $0.title.contains("Secure Input") })
    }

    @Test func theRightOptionKeyReleasesOnlyShortcutsThatWouldType() throws {
        _ = NSApplication.shared
        let hotkeys = Hotkeys()
        defer { hotkeys.stop() }
        #expect(Chord("alt+f20")?.types == true && Chord("alt+shift+f20")?.types == true)
        #expect(Chord("ctrl+alt+f20")?.types == false && Chord("alt+cmd+f20")?.types == false)
        #expect(Chord("shift+f20")?.types == false)
        let bindings = ["alt+f20", "ctrl+alt+shift+cmd+f20"].map {
            Shortcut(command: $0, title: $0, group: "Rektile", keys: $0)
        }
        func isFree(_ keys: String) throws -> Bool {
            // macOS refuses the same shortcut twice within one process.
            let chord = try #require(Chord(keys))
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                chord.code, chord.flags, EventHotKeyID(signature: 1, id: 1), GetApplicationEventTarget(), 0,
                &ref)
            if let ref { UnregisterEventHotKey(ref) }
            return status == noErr
        }
        hotkeys.rightOptionTypes = true
        try #require(hotkeys.replace(bindings).isEmpty)
        let (option, left, right): (UInt, UInt, UInt) = (NSEvent.ModifierFlags.option.rawValue, 0x20, 0x40)
        #expect(try !isFree("alt+f20"))
        hotkeys.follow(modifiers: option | right)
        #expect(try isFree("alt+f20") && !isFree("ctrl+alt+shift+cmd+f20"))
        hotkeys.follow(modifiers: option | left | right)
        #expect(try !isFree("alt+f20"))
        hotkeys.follow(modifiers: option | right)
        hotkeys.follow(modifiers: 0)
        #expect(try !isFree("alt+f20"))
    }

    @Test func registeredCarbonEventRoutesOnlyToTheMatchingAction() throws {
        _ = NSApplication.shared
        let hotkeys = Hotkeys()
        defer { hotkeys.stop() }
        let key = Shortcut(
            command: "palette", title: "Quick actions", group: "Rektile", keys: "ctrl+alt+shift+cmd+grave")
        var received: [String] = []
        hotkeys.onBinding = { received.append($0.command) }
        let conflicts = hotkeys.replace([key])
        try #require(conflicts.isEmpty)

        let delivered = try routeLocalHotkey(1)
        #expect(delivered == noErr)
        #expect(received == ["palette"])
        // A late event from a previous mode must never trigger the action
        // occupying that position in the new mode.
        let replacement = Shortcut(command: "balance-sizes", title: "Balance", group: "Rektile", keys: key.keys)
        try #require(hotkeys.replace([replacement]).isEmpty)
        _ = try routeLocalHotkey(1)
        #expect(received == ["palette"])
        _ = try routeLocalHotkey(2)
        #expect(received == ["palette", "balance-sizes"])
        hotkeys.stop()
        _ = try routeLocalHotkey(2)
        #expect(received == ["palette", "balance-sizes"])
    }
}

extension QuickPanelTests {
    @Test func draggingTheMapDividerIsOneUndoableEdit() async throws {
        _ = NSApplication.shared
        let manager = try Controller(persistent: false)
        let map = NSHostingView(rootView: WorkspaceMap(controller: manager))
        let rect = CGRect(x: 0, y: 0, width: 800, height: 450)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = map
        map.sizingOptions = []
        window.orderFront(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(180))
        let initial = manager.engine.workspace.ratio
        let primary = try #require(manager.engine.visibleTiles.first)
        let x = (primary.frame.rect.maxX + CGFloat(manager.engine.session.gap) / 2) / 2
        for (eventType, offset) in [
            (NSEvent.EventType.leftMouseDown, x), (.leftMouseDragged, x + 7),
            (.leftMouseDragged, 505), (.leftMouseDragged, 530), (.leftMouseUp, 530),
        ] {
            let event = try #require(
                NSEvent.mouseEvent(
                    with: eventType, location: CGPoint(x: offset, y: 225), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: eventType == .leftMouseUp ? 0 : 1))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(24))
        }
        #expect((65...68).contains(manager.engine.workspace.ratio))
        #expect(!manager.changingValue)
        try manager.dispatch("undo", activate: false)
        #expect(manager.engine.workspace.ratio == initial)
        #expect(!manager.history.canUndo)
    }
}

extension QuickPanelTests {
    @Test func composingAWordKeepsThePanelOpen() throws {
        _ = NSApplication.shared
        let controller = try Controller(persistent: false)
        let panel = QuickPanel(controller: controller)
        defer { panel.close() }
        panel.alphaValue = 0
        panel.orderFront(nil)
        let field = NSTextView(frame: CGRect(x: 0, y: 0, width: 50, height: 20))
        panel.contentView?.addSubview(field)
        #expect(panel.makeFirstResponder(field))
        func escape() throws {
            panel.sendEvent(
                try #require(
                    NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: panel.windowNumber, context: nil, characters: "",
                        charactersIgnoringModifiers: "", isARepeat: false, keyCode: 53)))
        }
        field.setMarkedText(
            "に", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0))
        try escape()
        #expect(panel.isVisible)
        field.unmarkText()
        try escape()
        #expect(!panel.isVisible)
    }

    @Test func dismissedPanelsReleaseTheirOwnerOnce() throws {
        _ = NSApplication.shared
        let controller = try Controller(persistent: false)
        let quick = QuickPanel(controller: controller)
        let grid = try GridPanel(controller: controller)
        var dismissed = 0
        quick.onDismiss = { dismissed += 1 }
        grid.onDismiss = { dismissed += 1 }
        for panel in [quick, grid] as [NSPanel] {
            panel.orderOut(nil)
            panel.orderOut(nil)
            panel.close()
        }
        #expect(dismissed == 2)
    }
}
