import Foundation
import Testing

@testable import Rektile

private func runCLI(_ command: [String], socket: String) async throws -> (Int32, String) {
    try await Task.detached {
        let cli = Process()
        let file = URL(fileURLWithPath: #filePath)
        let root = file.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        cli.executableURL = root.appendingPathComponent(".build/rektile")
        cli.arguments = command
        cli.environment = ["REKTILE_SOCKET": socket]
        let pipe = Pipe()
        cli.standardOutput = pipe
        cli.standardError = pipe
        try cli.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        cli.waitUntilExit()
        return (cli.terminationStatus, String(decoding: output, as: UTF8.self))
    }.value
}

@Test @MainActor func bloodClientTalksToLocalApp() async throws {
    let base = URL(fileURLWithPath: "/tmp/rektile-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: base) }
    let socket = base.appendingPathComponent("control.sock").path
    let server = ControlServer()
    var engine = Engine()
    try engine.observe([], areas: [WorkArea(id: 1, area: Frame(x: 0, y: 0, w: 1024, h: 800), page: 1)])
    try server.start(directory: base) { command in
        do {
            try engine.execute(command)
            return #"{"ok":true}"#
        } catch { return #"{"ok":false}"# }
    }
    defer { server.stop() }
    #expect(throws: SettingsError.self) { try ControlServer().start(directory: base) { _ in "" } }
    let success = try await runCLI(["layout", "grid"], socket: socket)
    #expect(success.0 == 0)
    #expect(success.1 == "{\"ok\":true}\n")
    #expect(engine.arrangement == .grid)
    let error = try await runCLI(["focus", "right"], socket: socket)
    #expect(error.0 == 1)
    #expect(error.1.contains("false"))
    let invalid = try await runCLI(["gap", "150"], socket: socket)
    #expect(invalid.0 == 2)
    #expect(engine.session.gap == 10)
}

@Test @MainActor func workspaceCLIAndEventSubscriber() async throws {
    let folder = URL(fileURLWithPath: "/tmp/rektile-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let socket = folder.appendingPathComponent("control.sock").path
    let manager = try Controller(persistent: false)
    try manager.selectProfile(.aerospace)
    let server = ControlServer()
    let events = server.subscriptions
    events.controller = manager
    manager.onChange = { [weak events] in events?.refresh() }
    manager.onBinding = { [weak events] in events?.triggered($0) }
    try server.start(directory: folder) { manager.reply(to: $0) }
    defer { server.stop() }

    let list = try await runCLI(["list-workspaces", "--all", "--count"], socket: socket)
    #expect(list.0 == 0 && list.1 == "31\n")
    let focused = try await runCLI(
        ["list-windows", "--focused", "--json", "--format", "%{window-id}%{workspace}%{focused}"],
        socket: socket)
    let json = try #require(JSONSerialization.jsonObject(with: Data(focused.1.utf8)) as? [[String: Any]])
    #expect(json.first?["window-id"] as? Int == 1)
    #expect(json.first?["workspace"] as? String == "1")
    #expect(json.first?["focused"] as? Bool == true)
    let modes = try await runCLI(["list-modes", "--current"], socket: socket)
    #expect(modes.1 == "main\n")
    let expression = "list-workspaces --monitor focused --empty no | workspace --stdin --wrap-around next"
    let evaluated = try await runCLI(["eval", expression], socket: socket)
    #expect(evaluated.0 == 0 && manager.workspaceKey == "2")
    let predicate = try await runCLI(["test", "%{app-name}", "~=", "mail"], socket: socket)
    #expect(predicate.0 == 0)
    let named = try await runCLI(["workspace", "Editor Desk"], socket: socket)
    #expect(named.0 == 0 && manager.workspaceKey == "Editor Desk")
    let callback = try await runCLI(["trigger-binding", "--mode", "main", "alt-1"], socket: socket)
    #expect(callback.0 == 0 && manager.workspaceKey == "1")
    let count = try await runCLI(["config", "--get", "mode.main.binding", "--keys"], socket: socket)
    #expect(count.1.split(whereSeparator: \.isNewline).count == 77)

    let known = try await runCLI(["complete", "subscribe"], socket: socket)
    #expect(Subscriptions.events.isSubset(of: Set(known.1.split(separator: "\n").map(String.init))))

    let client = Process()
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    let output = Pipe()
    client.executableURL = root.appendingPathComponent(".build/rektile")
    client.environment = ["REKTILE_SOCKET": socket]
    client.arguments = ["subscribe", "--all"]
    client.standardOutput = output
    try client.run()
    defer { if client.isRunning { client.terminate() } }
    for _ in 0..<100 {
        if events.count == 1 { break }
        try await Task.sleep(for: .milliseconds(15))
    }
    try #require(events.count == 1)
    let sent = try await runCLI(["trigger-binding", "--mode", "main", "alt-a"], socket: socket)
    #expect(sent.0 == 0 && manager.workspaceKey == "A")
    try manager.dispatch("workspace 1", activate: false)
    try manager.dispatch("layout rows", activate: false)
    try manager.dispatch("place 2 A", activate: false)
    let left = manager.engine.tiles.filter { $0.id != 3 }.map { tile in
        ObservedWindow(
            id: tile.id, frame: tile.frame, route: 0, app: tile.app, floating: tile.floating,
            sleeping: tile.sleeping, min_width: 0, min_height: 0)
    }
    try manager.engine.observe(left, areas: manager.displays.map(\.workArea), active: manager.engine.selected)
    events.refresh()
    try await Task.sleep(for: .milliseconds(80))
    server.stop()
    for _ in 0..<100 {
        if !client.isRunning { break }
        try await Task.sleep(for: .milliseconds(15))
    }
    try #require(!client.isRunning)
    let lines = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    #expect(lines.contains("focused-workspace-changed"))
    #expect(lines.contains("binding-triggered"))
    #expect(lines.contains("\"workspace\":\"A\""))
    #expect(lines.contains(#"{"_event":"layout-changed","layout":"rows","workspace":"1"}"#))
    #expect(
        lines.contains(#"{"_event":"window-moved","prevWorkspace":"1","windowId":2,"workspace":"A"}"#))
    #expect(lines.contains(#"{"_event":"window-closed","windowId":3,"workspace":"1"}"#))
    #expect(events.count == 0)
}
