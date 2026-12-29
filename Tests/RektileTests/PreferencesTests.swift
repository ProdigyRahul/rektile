import Foundation
import Testing

@testable import Rektile

@Test func validSettingsRoundTripThroughBlood() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = SettingsStore(directory: folder)
    var settings = try store.load().config
    #expect(settings.workspaces.count == 9)
    settings.gap = 6
    settings.modifier = "alt"
    settings.workspaces[1].layout = "split"
    settings.workspaces[1].name = "Research"
    settings.rules = [.init(bundleID: "org.example.Fixture", behavior: .float, workspace: 4)]
    settings.bindings = [.init(command: "zoom", keys: "cmd+ctrl+return")]
    let resolved = try store.save(settings)
    #expect(try store.load() == resolved)
    #expect(resolved.config.makeEngine().desks[1].layout == Arrangement.split.id)
    #expect(resolved.config.name(for: 2) == "Research")
    #expect(resolved.shortcuts.first { $0.command == "zoom" }?.keys == "ctrl+cmd+return")

    settings.gap = 200
    #expect(throws: SettingsError.self) { try store.save(settings) }
    #expect(try store.load() == resolved)
}

@Test func mapsEveryBloodShortcutToAPhysicalKey() throws {
    let shortcuts = try ResolvedSettings.defaults().shortcuts
    #expect(shortcuts.count == 63)
    let chords = shortcuts.compactMap { Chord($0.keys) }
    #expect(chords.count == 46)
    #expect(Set(chords).count == chords.count)
    #expect(Chord(keyCode: 4, flags: [.control, .option])?.name == "ctrl+alt+h")
    #expect(Chord("alt+shift+1")?.display == "⌥⇧1")
    #expect(Chord(keyCode: 4, flags: [.shift]) == nil)
    #expect(Chord("off") == nil)
    // A function key types nothing, so it works alone. It must match the engine.
    #expect(Chord(keyCode: 105, flags: [])?.name == "f13" && Chord("shift+f5") != nil && Chord("f") == nil)
    let bound = #"{"bindings":[{"command":"zoom","keys":"f13"}]}"#
    #expect(try ResolvedSettings.parse(Data(bound.utf8)).shortcuts.contains { $0.keys == "f13" })
}

@Test func settingsRejectUnknownOrConflictingBindings() throws {
    for source in [
        #"{"garbage":1}"#, #"{"rules":[{"bundleID":"test","workspace":0}]}"#,
        #"{"bindings":[{"command":"zoom","keys":"ctrl+alt+h"}]}"#, #"{"workspaces":[{"layout":"unknown"}]}"#,
    ] {
        #expect(throws: SettingsError.self) { try ResolvedSettings.parse(Data(source.utf8)) }
    }
}

@Test func recoveryRequiresMatchingProcessAndWindow() {
    let app = ApplicationInfo(pid: 7, name: "Sample", bundleID: "app", launched: 70, hidden: false)
    let orphan = CGRect(x: 1700, y: 800, width: 200, height: 100)
    let marker = ParkedFrame(
        pid: 7, launched: 70, bundleID: "app", original: .zero, parked: orphan, minimized: false)
    let snapshot = WindowSnapshot(rect: orphan, minimized: false, fullscreen: false)
    #expect(marker.matches(app, snapshot))
    let restarted = ApplicationInfo(pid: 7, name: "Sample", bundleID: "app", launched: 100, hidden: false)
    #expect(!marker.matches(restarted, snapshot))
    #expect(!marker.matches(app, .init(rect: .zero, minimized: false, fullscreen: false)))
}

@Test func savesFollowConfigurationSymlinksAndLeaveExternalEditsAlone() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let actual = folder.appendingPathComponent("dotfile.json")
    let store = SettingsStore(directory: folder)
    try Data("{}".utf8).write(to: actual)
    try FileManager.default.createSymbolicLink(at: store.url, withDestinationURL: actual)
    let prior = try store.read()
    var preferences = try prior.resolve().config
    preferences.gap = 42
    let first = try store.write(preferences, replacing: prior)
    #expect(try store.load().config.gap == 42)
    #expect(try FileManager.default.destinationOfSymbolicLink(atPath: store.url.path) == actual.path)
    let external = Data(#"{"margin":9}"#.utf8)
    try external.write(to: actual)
    #expect(throws: SettingsStore.WriteError.changed) {
        try store.write(preferences, replacing: first.revision)
    }
    #expect(try Data(contentsOf: actual) == external)
}
