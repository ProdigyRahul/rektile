import Foundation
import Testing

@testable import Rektile

private let display = WorkArea(id: 42, area: Frame(x: 0, y: 0, w: 1440, h: 900), page: 0)
private let example = (1...3).map {
    ObservedWindow(
        id: UInt64($0), frame: Frame(x: 50, y: 60, w: 600, h: 500), route: 0, app: 0, floating: false,
        sleeping: false,
        min_width: 0, min_height: 0)
}

@Test func nativeFramesMatchBloodPreview() throws {
    var model = Engine()
    try model.observe(example, areas: [display], active: 1)
    #expect(
        model.visibleTiles.map { $0.frame.rect } == [
            CGRect(x: 12, y: 12, width: 787, height: 876),
            CGRect(x: 809, y: 12, width: 619, height: 433),
            CGRect(x: 809, y: 455, width: 619, height: 433),
        ])
    try model.execute("move right")
    #expect(model.tiles.map(\.id) == [2, 1, 3])
    try model.execute("send 2")
    #expect(model.visibleTiles.count == 2)
    try model.execute("workspace 2")
    #expect(model.selected == 1)
    #expect(model.visibleTiles.count == 1)
    try model.observe([], areas: [display])
    #expect(model.tiles.isEmpty)
}

@Test func unchangedTablesShareStorageWithHistory() throws {
    func address<T>(_ table: [T]) -> Int { table.withUnsafeBytes { Int(bitPattern: $0.baseAddress) } }
    var model = Engine()
    try model.observe(example, areas: [display], active: 1)
    let first = model
    try model.execute("focus right")
    #expect(model.selected != first.selected && first.selected == 1)
    #expect(address(model.screens) == address(first.screens))
    var other = first
    try other.execute("workspace 2")
    #expect(other.page == 2 && address(other.tiles) == address(first.tiles))
    let frames = first.tiles.map(\.frame.rect)
    try model.execute("move left")
    #expect(address(model.tiles) != address(first.tiles))
    #expect(model.tiles.map(\.id) != first.tiles.map(\.id))
    #expect(first.tiles.map(\.frame.rect) == frames && first.tiles.map(\.id) == [1, 2, 3])
}

@Test func invalidTransactionLeavesStateAlone() throws {
    var model = Engine()
    try model.observe(example, areas: [display], active: 3)
    #expect(throws: EngineError.invalidState) { try model.observe(example, areas: []) }
    #expect(throws: EngineError.invalidState) { try model.observe(example + example, areas: [display]) }
    #expect(throws: EngineError.invalidCommand) { try model.execute("send 10") }
    #expect(throws: EngineError.unavailable) { try model.execute("focus right") }
    #expect(model.selected == 3)
    #expect(model.tiles.count == 3)
    #expect(model.currentScreen?.id == 42)
}

@Test func menuLayoutsAndGrammarAgree() throws {
    var model = Engine()
    try model.observe(example, areas: [display], active: 1)
    for layout in Arrangement.allCases {
        let command = "layout \(layout.name)"
        #expect(Engine.accepts(command))
        try model.execute(command)
        #expect(model.arrangement == layout)
    }
    #expect(!Engine.accepts("layout invalid"))
}
