import Common

@MainActor public func startMeasurement() async throws {
    let scope = ParentScope()
    scope.check()
    isCli = false
    config = Config()
    config.persistentWorkspaces = ["1", "2"]
    Workspace.garbageCollectUnusedWorkspaces()
    _ = Workspace.get(byName: "1").focusWorkspace()
    try await runRefreshSessionBlocking(.startup)
    guard MacWindow.allWindows.count == scope.count else { exit(81) }
    scope.listen { index in
        guard scope.mode != "snap",
            case .cmd(let command) = parseCommand(scope.command(index))
        else { exit(82) }
        try await runLightSession(.hotkeyBinding, .forceRun) {
            let result = try await command.run(.defaultEnv, .emptyStdin)
            guard result.exitCode == 0 else { exit(83) }
        }
    }
}
