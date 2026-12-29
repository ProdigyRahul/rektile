import Foundation
import Testing

@testable import Rektile

@MainActor
struct WindowSettingsTests {
    private func temporaryStore() throws -> SettingsStore {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return SettingsStore(directory: folder)
    }

    /// The exact members that 0.4.12 writes, with values other than the defaults.
    @Test func settingsFromAnEarlierVersionLoadUnchanged() throws {
        let desk = #"{"layout":"grid","name":"Code","ratio":60}"#
        let source = """
            {"bindings":[{"command":"float","keys":"off"}],"gap":7,"margin":0,"modifier":"alt",
            "rules":[{"behavior":"float","bundleID":"org.example.Fixture"}],"smart":true,"version":1,
            "workspaces":[\(Array(repeating: desk, count: 9).joined(separator: ","))]}
            """
        let config = try ResolvedSettings.parse(Data(source.utf8)).config
        #expect(config.gap == 7 && config.margin == 0 && config.smart && config.modifier == "alt")
        #expect(config.workspaces == Array(repeating: .init(name: "Code", layout: "grid", ratio: 60), count: 9))
        #expect(config.rules.map(\.behavior) == [.float] && config.bindings.map(\.keys) == ["off"])
        #expect(config.soloWidth == 0)
        #expect(config == (try ResolvedSettings.parse(config.encoded()).config))
    }

    @Test(arguments: [Keymap.rektile, .aerospace, .omarchy])
    func singleWindowWidthIsSavedForEveryKeymap(_ keymap: Keymap) throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let app = try Controller(store: store, support: store.directory)
        try app.selectProfile(keymap)
        app.changePreviewCount(1)
        try app.dispatch("solo-width 720", activate: false)
        app.flush()
        #expect(try store.load().config.soloWidth == 720)
        try app.dispatch("undo", activate: false)
        app.flush()
        #expect(try store.load().config.soloWidth == 0)

        var external = try store.load().config
        external.soloWidth = 900
        try store.save(external)
        try app.reload()
        #expect(app.engine.session.solo == 900)
        #expect(try Controller(store: store, support: store.directory).engine.session.solo == 900)
        #expect(throws: EngineError.invalidCommand) { try app.dispatch("solo-width 479", activate: false) }
    }
}
