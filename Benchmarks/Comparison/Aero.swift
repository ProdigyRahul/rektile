import Common

@MainActor public func startMeasurement() async throws {
    let scope = ParentScope()
    scope.check()
    unsafe _isCli = false
    unsafe _isUnitTest = false
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
    config = Config()
    config.persistentWorkspaces = ["1", "2"]
    Workspace.garbageCollectUnusedWorkspaces()
    _ = Workspace.getOrCreate(byName: "1").focusWorkspace()
    await runHeavyCompleteRefreshSession(.startup, assumeCancellable: false)
    guard MacWindow.allWindows.count == scope.count else { exit(81) }
    scope.listen { index in
        guard scope.mode != "snap",
            case .cmd(let command) = parseCommand(
                scope.command(index), allowExecAndForget: false, allowEval: false)
        else { exit(82) }
        try await runLightSession(.hotkeyBinding, .forceRun) {
            let result = await command.run(.defaultEnv, .emptyStdin)
            guard result.exitCode.rawValue == 0 else { exit(83) }
        }
    }
}
