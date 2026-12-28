import AppKit
import Testing

@testable import Raktile

@Suite(.enabled(if: ProcessInfo.processInfo.environment["RAKTILE_UI_TEST"] == "1"))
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
}
