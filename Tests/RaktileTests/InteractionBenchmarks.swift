import AppKit
import SwiftUI
import Testing

@testable import Raktile

/// Opt-in release measurements. No user desktop inspection, global
/// registration or real keyboard events. Each case keeps a result alive.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["RAKTILE_INTERACTION_BENCH"] == "1"))
@MainActor
struct InteractionBenchmarks {
    private func measure(_ name: String, samples: Int, iterations: Int, run: () throws -> Int) throws {
        var checksum = 0
        var times: [UInt64] = []
        for round in 0..<(samples + 3) {
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<iterations { checksum &+= try run() }
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            if round >= 3 { times.append(elapsed / UInt64(iterations)) }
        }
        let payload: [String: Any] = [
            "case": name, "iterations": iterations, "checksum": checksum, "nanoseconds": times,
        ]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        print("MEASUREMENT " + String(decoding: data, as: UTF8.self))
        #expect(checksum != 0)
    }

    @Test func controlSurface() throws {
        _ = NSApplication.shared
        let app = try Controller(persistent: false)
        try app.selectProfile(.omarchy)
        let search = ActionSearch(app)
        let queries = ["t", "to", "top", "top l", "top le", "top left", "top left sixth"]
        let count = search.items.count
        print("Action count \(count)")
        try measure("build-actions", samples: 31, iterations: 10) {
            let menu = ActionSearch(app)
            return menu.items.count
        }
        try measure("filter-seven-prefixes", samples: 31, iterations: 5) {
            var matches = 0
            for query in queries {
                search.query = query
                matches &+= search.filtered.count
                matches &+= search.selected == nil ? 0 : 1
            }
            return matches
        }
        try measure("open-and-layout-panel", samples: 21, iterations: 1) {
            autoreleasepool {
                let panel = QuickPanel(controller: app)
                panel.alphaValue = 0
                panel.contentView?.layoutSubtreeIfNeeded()
                let width = Int(panel.contentView?.bounds.width ?? 0)
                panel.close()
                return width
            }
        }
        let focus = try #require(app.currentShortcuts.first { $0.command == "focus next" })
        try measure("invoke-focus", samples: 31, iterations: 100) {
            try app.invoke(focus, activate: false)
            return Int(app.engine.selected)
        }
        try app.selectProfile(.aerospace)
        try measure("bridge-follow", samples: 31, iterations: 100) {
            let target = app.engine.page == 1 ? "W" : "1"
            try app.engine.execute("move-node-to-workspace --focus-follows-window " + target)
            return Int(app.engine.selected)
        }
        try measure("bridge-workspace", samples: 31, iterations: 100) {
            try app.engine.execute(app.engine.page == 1 ? "workspace W" : "workspace 1")
            return Int(app.engine.page)
        }
        try measure("bridge-focus", samples: 31, iterations: 100) {
            try app.engine.execute("focus --wrap-around dfs-next")
            return Int(app.engine.selected)
        }
        try measure("bridge-custom", samples: 31, iterations: 100) {
            try app.engine.execute("place-frame custom center 500 r0.5 0 0")
            return Int(app.engine.selectedTile?.frame.w ?? 0)
        }
    }
}
