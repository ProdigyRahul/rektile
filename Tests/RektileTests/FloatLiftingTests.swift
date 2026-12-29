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
    #expect(app.input.liftsFloats == nil && app.engine.windowsToLift(focused: app.engine.selected).isEmpty)
    try app.setLiftsFloats(true)
    #expect(app.input.liftsFloats == true)
    #expect(try JSONDecoder().decode(InputProfile.self, from: JSONEncoder().encode(app.input)) == app.input)
    try app.setLiftsFloats(false)
    #expect(app.input.liftsFloats == nil)
}
