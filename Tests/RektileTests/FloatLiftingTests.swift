import Foundation
import Testing

@testable import Rektile

@Test @MainActor func anAppThatActivatesItselfWhenRaisedIsLeftAlone() throws {
    let app = try Controller(persistent: false)
    app.confirmedFocus = app.engine.selected
    // Nothing was raised, or long ago, or the user clicked.
    #expect(!app.returnsFocus(from: 77, clicked: false))
    app.lifting.asked[77] = .now - .seconds(2)
    #expect(!app.returnsFocus(from: 77, clicked: false))
    app.lifting.asked[77] = .now
    #expect(!app.returnsFocus(from: 77, clicked: true) && app.lifting.intrusive.isEmpty)
    app.lifting.asked[77] = .now
    #expect(app.returnsFocus(from: 77, clicked: false) && app.lifting.intrusive == [77])
    // Only once for each time it was raised.
    #expect(!app.returnsFocus(from: 77, clicked: false))
}

@Test @MainActor func floatingWindowsAreLiftedOnlyIfAsked() throws {
    let app = try Controller(persistent: false)
    #expect(app.input.liftsFloats == nil && app.input.snapping.together == nil)
    try app.setLiftsFloats(true)
    #expect(app.input.liftsFloats == true)
    #expect(try JSONDecoder().decode(InputProfile.self, from: JSONEncoder().encode(app.input)) == app.input)
    try app.setLiftsFloats(false)
    #expect(app.input.liftsFloats == nil)
}

@Test @MainActor func windowsSnappedSideBySideBelongTogether() throws {
    let app = try Controller(persistent: false)
    try app.selectProfile(.rectangle)
    let ids = app.engine.visibleTiles.map(\.id)
    try app.dispatch("snap left-half --window-id \(ids[0])", activate: false)
    try app.dispatch("snap right-half --window-id \(ids[1])", activate: false)
    #expect(app.engine.windowsToLift(focused: ids[0], floats: false, snapped: true) == [ids[1]])
    #expect(app.engine.windowsToLift(focused: ids[1], floats: false, snapped: true) == [ids[0]])
    #expect(app.engine.windowsToLift(focused: ids[0], floats: false, snapped: false).isEmpty)
    try app.changeSnapping { choice in
        var options = choice.snapping
        options.together = true
        choice.snap = options
    }
    #expect(app.input.snapping.together == true)
}
