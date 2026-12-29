import Foundation
import Testing

@testable import Rektile

@MainActor
struct PeekTests {
    /// There are no applications here, so no window is contacted or moved.
    private func live(_ body: (Controller, (String) throws -> Shortcut) throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = try Controller(
            store: SettingsStore(directory: directory), support: directory,
            desktop: DesktopSource(
                displays: { [PreviewDesktop.display] }, applications: { [] }, frontmost: { nil },
                activate: { _ in }))
        app.access.trusted = { true }
        app.access.everyApp = { nil }
        app.start()
        defer { app.pause() }
        // Another scan can replace the first one before it has the display.
        for _ in 0..<200 where app.engine.screens.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(app.isLive && app.engine.page == 1)
        try body(app) { command in try #require(app.shortcuts.first { $0.command == command }) }
    }

    @Test func aLongPressReturnsAndAShortOneStays() async throws {
        try await live { app, key in
            app.setPeek(true)
            let third = try key("workspace 3")
            app.receiveShortcut(try key("workspace 2"))
            let previous = app.engine.session.previous
            app.receiveShortcut(third)
            app.releaseShortcut(third, held: .milliseconds(120), clicked: false)
            #expect(app.engine.page == 3)
            app.receiveShortcut(try key("workspace 2"))
            app.engine.session.previous = previous
            app.receiveShortcut(third)
            app.releaseShortcut(third, held: .milliseconds(500), clicked: false)
            #expect(app.engine.page == 2 && app.engine.session.previous == previous)
            // Its key was released already, so nothing is left to undo.
            app.releaseShortcut(third, held: .seconds(9), clicked: false)
            #expect(app.engine.page == 2)
        }
    }

    @Test func anythingElseDuringThePressKeepsTheWorkspace() async throws {
        try await live { app, key in
            let (second, third) = (try key("workspace 2"), try key("workspace 3"))
            app.receiveShortcut(second)
            app.releaseShortcut(second, held: .seconds(1), clicked: false)
            #expect(app.engine.page == 2, "It is off by default")
            app.setPeek(true)
            app.receiveShortcut(third)
            app.releaseShortcut(third, held: .seconds(1), clicked: true)
            #expect(app.engine.page == 3)
            app.receiveShortcut(second)
            app.receiveShortcut(third)
            app.releaseShortcut(second, held: .seconds(1), clicked: false)
            #expect(app.engine.page == 3, "Another workspace key was pressed later")
        }
    }
}
