import Darwin
import Foundation

/// The event stream is bounded and nonblocking. A slow consumer loses
/// only its own stream and can reconnect for a fresh state snapshot.
@MainActor
final class Subscriptions {
    private struct Client {
        let watcher: DispatchSourceRead
        let filter: Set<String>
    }

    private struct State {
        var page: String
        var previous: String
        var window: UInt64
        var monitor: Int
        var mode: String
        var windows: Set<UInt64>
        @MainActor init(_ controller: Controller) {
            let engine = controller.engine
            page = controller.workspaceKey
            previous = engine.key(engine.session.previous)
            window = engine.selected
            monitor = (engine.screens.firstIndex { $0.page == engine.page } ?? 0) + 1
            mode = controller.bindingMode
            windows = Set(engine.tiles.map(\.id))
        }
    }

    static let events: Set<String> = [
        "focus-changed", "focused-monitor-changed", "focused-workspace-changed", "mode-changed",
        "window-detected", "binding-triggered",
    ]
    private var clients: [Int32: Client] = [:]
    private var previous: State?
    weak var controller: Controller?
    var count: Int { clients.count }

    func attach(fd: Int32, request: String) -> Bool {
        guard let controller, clients.count < 24 else { return false }
        let args = Set(request.split(separator: " ").dropFirst().map(String.init))
        let filter = args.contains("--all") ? Self.events : args.subtracting(["--no-send-initial"])
        guard !filter.isEmpty, filter.isSubset(of: Self.events),
            fcntl(fd, F_SETFL, O_NONBLOCK) == 0
        else { return false }
        let watcher = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        watcher.setEventHandler { [weak self] in self?.drop(fd) }
        watcher.setCancelHandler { @Sendable in close(fd) }
        clients[fd] = Client(watcher: watcher, filter: filter)
        watcher.resume()
        let state = State(controller)
        previous = state
        if !args.contains("--no-send-initial") { report(state, old: nil, only: fd) }
        return true
    }

    func stop() {
        for client in clients.values { client.watcher.cancel() }
        clients.removeAll()
        previous = nil
    }

    func refresh() {
        guard !clients.isEmpty, let controller else { return }
        let state = State(controller)
        report(state, old: previous)
        previous = state
    }

    func triggered(_ shortcut: Shortcut) {
        guard !clients.isEmpty else { return }
        emit(
            "binding-triggered",
            ["mode": shortcut.mode, "binding": shortcut.keys.replacingOccurrences(of: "+", with: "-")])
    }

    private func drop(_ fd: Int32) {
        clients.removeValue(forKey: fd)?.watcher.cancel()
        if clients.isEmpty { previous = nil }
    }

    private func report(_ state: State, old: State?, only: Int32? = nil) {
        if old?.monitor != state.monitor {
            emit("focused-monitor-changed", ["workspace": state.page, "monitorId": state.monitor], only: only)
        }
        if old?.page != state.page {
            emit(
                "focused-workspace-changed", ["workspace": state.page, "prevWorkspace": state.previous],
                only: only)
        }
        if old?.mode != state.mode { emit("mode-changed", ["mode": state.mode], only: only) }
        if old?.window != state.window || old?.page != state.page {
            emit("focus-changed", ["workspace": state.page, "windowId": state.window], only: only)
        }
        if let old, let controller {
            for id in state.windows.subtracting(old.windows).sorted() {
                guard let app = controller.labels[id],
                    let tile = controller.engine.tiles.first(where: { $0.id == id })
                else { continue }
                emit(
                    "window-detected",
                    [
                        "windowId": id, "workspace": controller.engine.key(tile.page),
                        "appBundleId": app.bundleID, "appName": app.name,
                    ], only: only)
            }
        }
    }

    private func emit(_ name: String, _ fields: [String: Any], only: Int32? = nil) {
        var object = fields
        object["_event"] = name
        guard var data = try? JSONSerialization.data(withJSONObject: object, options: .sortedKeys) else {
            return
        }
        data.append(10)
        for (fd, client) in clients where (only == nil || fd == only) && client.filter.contains(name) {
            let written = data.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, 0) }
            if written != data.count { drop(fd) }
        }
    }
}
