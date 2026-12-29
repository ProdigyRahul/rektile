import AppKit

// Compiled in temporary checkouts only. Each build accepts a one-byte
// index into a fixed command table, never an arbitrary command.
/// The test app and, in the case with several apps, its helper processes.
let benchmarkPIDs: [pid_t] = {
    let helpers = (ProcessInfo.processInfo.environment["BENCH_PIDS"] ?? "").split(separator: ",")
    return [getppid()]
        + helpers.compactMap { pid_t($0) }.filter {
            NSRunningApplication(processIdentifier: $0)?.bundleIdentifier == "app.rektile.benchmark.fixture"
        }
}()

@MainActor
final class ParentScope {
    let pid = getppid()
    let mode: String
    let count: Int
    let parent: NSRunningApplication
    var reader: DispatchSourceRead?
    let snaps = [
        "left-half", "right-half", "top-half", "bottom-half", "top-left", "bottom-right",
        "top-right", "bottom-left", "first-third", "center-third", "last-third", "maximize",
    ]
    let transfers = [
        "move-node-to-workspace 2", "workspace 2", "move-node-to-workspace --focus-follows-window 1",
        "move-node-to-workspace --focus-follows-window 2", "workspace-back-and-forth",
        "workspace-back-and-forth", "move-node-to-workspace --focus-follows-window 1",
    ]
    init() {
        guard let app = NSRunningApplication(processIdentifier: pid),
            app.bundleIdentifier == "app.rektile.benchmark.fixture",
            app.activationPolicy == .accessory, AXIsProcessTrusted(),
            let mode = ProcessInfo.processInfo.environment["BENCH_CASE"],
            let count = Int(ProcessInfo.processInfo.environment["BENCH_COUNT"] ?? ""),
            ["snap", "split", "apps", "workspace"].contains(mode), (1...12).contains(count)
        else { exit(77) }
        self.mode = mode
        self.count = count
        parent = app
    }
    func check() {
        guard pid == getppid(), !parent.isTerminated,
            NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { exit(78) }
    }
    func listen(_ run: @escaping @MainActor (Int) async throws -> Void) {
        let source = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
        reader = source
        source.setEventHandler {
            var byte: UInt8 = 0
            guard read(STDIN_FILENO, &byte, 1) == 1, byte != 255 else { exit(0) }
            let index = Int(byte)
            Task { @MainActor in
                self.check()
                do { try await run(index) } catch { exit(79) }
            }
        }
        source.resume()
        FileHandle.standardOutput.write(Data("READY\n".utf8))
    }
    func command(_ index: Int) -> String {
        switch mode {
        case "snap": return "snap " + snaps[index]
        case "split", "apps": return index == 0 ? "layout v_tiles" : "layout h_tiles"
        default: return transfers[index]
        }
    }
}
