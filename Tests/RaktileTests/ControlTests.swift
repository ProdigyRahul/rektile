import Foundation
import Testing

@testable import Raktile

private func runCLI(_ command: [String], socket: String) async throws -> (Int32, String) {
    try await Task.detached {
        let cli = Process()
        let file = URL(fileURLWithPath: #filePath)
        let root = file.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        cli.executableURL = root.appendingPathComponent(".build/raktile")
        cli.arguments = command
        cli.environment = ["RAKTILE_SOCKET": socket]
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
    let base = URL(fileURLWithPath: "/tmp/raktile-\(UUID().uuidString)")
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
