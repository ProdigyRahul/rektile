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
        #expect(!enhanced.pause(1) && !enhanced.pause(2))
        enhanced.resume()
        #expect(log().isEmpty, "Other apps cost no request")

        enhanced.learn(true, for: 1)
        #expect(enhanced.pause(1) && !enhanced.pause(1))
        // A scan in between sees it off, but must not take that for news.
        enhanced.learn(false, for: 1)
        enhanced.resume()
        enhanced.resume()
        #expect(log() == ["read 1", "false 1", "true 1"])
        #expect(enhanced.pause(1))
        enhanced.learn(true, for: 2)
        enhanced.forget(except: [1])
        #expect(!enhanced.pause(2))

        // The tool that wanted it has quit since the last scan.
        let other = EnhancedInterface(
            read: { _ in false }, write: { _, _ in Issue.record("Nothing to restore") })
        other.learn(true, for: 1)
        #expect(!other.pause(1))
        other.resume()
    }
}

extension AccessibilityTests {
    /// AppKit animates moves while the attribute is on, and a window that is
    /// moved and resized then never reaches its place.
    @Test @MainActor func windowsArriveWhileAnAppAnimatesItsMoves() async throws {
        let session = try await Session()
        let app = session.app
        let element = AXUIElement.application(session.fixture.processIdentifier)
        let key = "AXEnhancedUserInterface"
        #expect(try await session.eventually { session.arranged() })
        _ = element.setFlag(key, true)
        try #require(element.flag(key))
        // The next scan finds out.
        app.scheduleScan(.structure, immediately: true)
        await app.refreshTask?.value

        for command in ["layout v_tiles", "layout h_tiles", "workspace 2", "workspace 1"] {
            try app.dispatch(command, activate: false)
            await app.writeTask?.value
            #expect(session.arranged(), "\(command)")
            #expect(element.flag(key), "\(command)")
        }
        _ = element.setFlag(key, false)
        await session.end()
        #expect(!element.flag(key))
    }
}
