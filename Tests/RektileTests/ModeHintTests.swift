import AppKit
import Testing

@testable import Rektile

@MainActor
struct ModeHintTests {
    @Test func thePanelListsTheKeysOfTheModeAndNeverTakesTheKeyboard() throws {
        let app = try Controller(persistent: false)
        try app.selectProfile(.aerospace)
        try app.enterMode("service")
        #expect(app.modeHints.panel == nil, "Nothing appears in the preview")
        let hint = ModeHint(app)
        #expect(hint.name == "Service" && hint.keys.count == app.currentShortcuts.count)
        #expect(hint.keys.contains { $0.id == "escape" } && hint.keys.allSatisfy { !$0.title.isEmpty })
        let hints = ModeHints(alpha: 0)
        hints.show(app)
        let panel = try #require(hints.panel)
        #expect(!panel.canBecomeKey && !panel.canBecomeMain && panel.ignoresMouseEvents)
        let area = try #require(app.currentScreen?.visibleFrame)
        #expect(area.contains(panel.frame))
        hints.update(app)
        #expect(hints.panel == nil)
    }
}

/// These run with the other real windows, in `make test-ax`.
extension AccessibilityTests {
    @Test @MainActor func aPauseInAModeShowsItsKeysUntilItEnds() async throws {
        let session = try await Session()
        let app = session.app
        let config =
            "[mode.main.binding]\nalt-s = 'mode size'\n[mode.size.binding]\nesc = 'mode main'\nh = 'focus left'"
        try app.useProfile(
            InputProfile(keymap: .personal), imported: AeroProfile.parse(Data(config.utf8)), save: false)
        try app.enterMode("size")
        #expect(app.modeHints.panel == nil, "Whoever knows the keys sees nothing")
        try app.enterMode("main")
        try await Task.sleep(for: ModeHints.delay + .milliseconds(150))
        #expect(app.modeHints.panel == nil)
        try app.enterMode("size")
        #expect(try await session.eventually { app.modeHints.panel?.isVisible == true })
        try app.enterMode("main")
        #expect(app.modeHints.panel == nil)
        await session.end()
    }
}
