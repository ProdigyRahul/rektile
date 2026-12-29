import AppKit
import Testing
import os

@testable import Rektile

struct EnhancedInterfaceTests {
    @Test func onlyAppsThatHaveItOnAreAsked() {
        let state = OSAllocatedUnfairLock(initialState: (on: true, log: [String]()))
        let enhanced = EnhancedInterface(
            read: { pid in
                state.withLock { state in
                    state.log.append("read \(pid)")
                    return state.on
                }
            },
            write: { pid, on in
                state.withLock { state in
                    state.log.append("\(on) \(pid)")
                    state.on = on
                }
            })
        func log() -> [String] {
            state.withLock { state in
                defer { state.log = [] }
                return state.log
            }
        }
        enhanced.learn(false, for: 1)
        #expect(enhanced.pause(1) == nil && enhanced.pause(2) == nil)
        #expect(log().isEmpty, "Other apps cost no request")

        enhanced.learn(true, for: 1)
        let pause = enhanced.pause(1)
        #expect(pause != nil && enhanced.pause(1) == nil)
        // A scan in between sees it off, but must not take that for news.
        enhanced.learn(false, for: 1)
        pause?.end()
        #expect(log() == ["read 1", "false 1", "true 1"])
        #expect(enhanced.pause(1) != nil)
        enhanced.learn(true, for: 2)
        enhanced.forget(except: [1])
        #expect(enhanced.pause(2) == nil)

        // The tool that wanted it has quit since the last scan.
        let other = EnhancedInterface(
            read: { _ in false }, write: { _, _ in Issue.record("Nothing to restore") })
        other.learn(true, for: 1)
        #expect(other.pause(1) == nil)
    }
}

extension AccessibilityTests {
    @Test @MainActor func theAttributeIsLearnedByAScanAndRestored() async throws {
        let session = try await Session()
        let pid = session.fixture.processIdentifier
        let element = AXUIElement.application(pid)
        let key = "AXEnhancedUserInterface"
        let info = await session.desktop.applications()
        let server = session.app.server
        #expect(server.enhanced.pause(pid) == nil)
        let direct = element.overview(focus: true)
        #expect(direct.windows?.count == element.windows?.count && direct.focused == element.focusedWindow)

        _ = element.setFlag(key, true)
        try #require(element.flag(key))
        _ = await server.scan(apps: info, frontmost: pid, rules: [])
        let window = try #require(session.windows.first)
        let from = try #require(window.snapshot()?.rect)
        let target = CGRect(x: from.minX + 40, y: from.minY + 30, width: 520, height: 300)
        let pause = try #require(server.enhanced.pause(pid))
        #expect(!element.flag(key))
        // Without the pause this window never gets to the new position.
        #expect(window.place(target, from: from))
        #expect(window.snapshot()?.rect.approximatelyEquals(target) == true)
        pause.end()
        #expect(element.flag(key))
        _ = element.setFlag(key, false)
        await session.end()
    }
}
