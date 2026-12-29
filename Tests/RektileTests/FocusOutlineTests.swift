import AppKit
import Testing

@testable import Rektile

@Test @MainActor func theOutlineFindsTheWindowOfATile() throws {
    func window(_ number: Int, pid: Int, layer: Int = 0, _ frame: CGRect) -> [String: Any] {
        [
            kCGWindowNumber as String: number, kCGWindowOwnerPID as String: pid,
            kCGWindowLayer as String: layer, kCGWindowBounds as String: frame.dictionaryRepresentation,
        ]
    }
    let tile = CGRect(x: 10, y: 40, width: 600, height: 500)
    let other = CGRect(x: 620, y: 40, width: 600, height: 500)
    let list = [
        window(1, pid: 9, layer: 25, tile), window(2, pid: 9, CGRect(x: 0, y: 0, width: 20, height: 20)),
        window(3, pid: 9, other), window(4, pid: 8, tile), window(5, pid: 9, tile.offsetBy(dx: 1, dy: 0)),
    ]
    #expect(FocusOutline.Target.find(pid: 9, frame: tile, in: list)?.number == 5)
    // An app that kept another size: its front window, where it really is.
    let kept = FocusOutline.Target.find(pid: 9, frame: .init(x: 10, y: 40, width: 300, height: 500), in: list)
    #expect(kept == FocusOutline.Target(number: 3, frame: other))
    #expect(FocusOutline.Target.find(pid: 7, frame: tile, in: list) == nil)
}

@Test @MainActor func theOutlineIsAChoiceAndNeverShowsInThePreview() throws {
    let app = try Controller(persistent: false)
    #expect(app.input.outline == nil)
    try app.setOutline(.always)
    app.confirmedFocus = app.engine.selected
    #expect(app.input.outline == .always && app.outline.windowNumber == nil)
    let saved = try JSONEncoder().encode(app.input)
    #expect(try JSONDecoder().decode(InputProfile.self, from: saved).outline == .always)
    try app.setOutline(nil)
    #expect(app.input.outline == nil)
}

extension AccessibilityTests {
    @Test @MainActor func theOutlineFollowsTheFocusedWindow() async throws {
        let session = try await Session()
        let app = session.app
        let ids = app.engine.visibleTiles.map(\.id)
        /// Right below the window, and as far around it on every side.
        func surrounds(_ id: UInt64) -> Bool {
            guard let own = app.outline.windowNumber, let top = NSScreen.screens.first?.frame.maxY,
                let tile = app.engine.tiles.first(where: { $0.id == id }), let pid = app.labels[id]?.pid
            else { return false }
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
            guard let list, let target = FocusOutline.Target.find(pid: pid, frame: tile.frame.rect, in: list)
            else { return false }
            let numbers = list.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
            guard let index = numbers.firstIndex(of: target.number), numbers.count > index + 1 else {
                return false
            }
            let around = target.frame.insetBy(dx: -FocusOutline.width, dy: -FocusOutline.width)
            return numbers[index + 1] == own && target.frame.approximatelyEquals(tile.frame.rect, tolerance: 3)
                && app.outline.frame == Display.accessibilityRect(around, primaryTop: top)
        }
        try app.setOutline(.always)
        for id in ids + ids {
            try app.dispatch("raise \(id)", activate: true)
            #expect(try await session.eventually { surrounds(id) && app.confirmedFocus == id })
        }
        try app.dispatch("layout v_tiles", activate: true)
        #expect(try await session.eventually { session.arranged() && surrounds(ids[2]) })
        app.isDragging = true
        #expect(app.outline.windowNumber == nil)
        app.isDragging = false
        try app.dispatch("workspace 2", activate: true)
        #expect(try await session.eventually { session.shown().isEmpty && app.outline.windowNumber == nil })
        try app.dispatch("workspace 1", activate: true)
        #expect(try await session.eventually { surrounds(app.engine.selected) })

        // Windows that nobody tiles have one too.
        try app.selectProfile(.rectangle)
        for id in ids {
            try app.dispatch("raise \(id)", activate: true)
            #expect(try await session.eventually { surrounds(id) && app.confirmedFocus == id })
        }
        try app.dispatch("snap left-half", activate: true)
        #expect(try await session.eventually { surrounds(ids[2]) })

        // For a moment only, and not again while the focus stays.
        try app.setOutline(.flash)
        try app.dispatch("raise \(ids[0])", activate: true)
        #expect(try await session.eventually { surrounds(ids[0]) })
        #expect(try await session.eventually { app.outline.windowNumber == nil })
        app.scheduleScan(.frame, immediately: true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(app.outline.windowNumber == nil)
        try app.setOutline(nil)
        await session.end()
    }
}
