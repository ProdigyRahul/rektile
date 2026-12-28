import Foundation

/// Bounds only. No titles, document paths, screenshots or window contents.
/// PID plus process launch time prevents matching an unrelated future app.
struct ParkedFrame: Codable, Equatable, Sendable {
    var pid: pid_t
    var launched: TimeInterval
    var bundleID: String
    var original: CGRect
    var parked: CGRect
    var minimized: Bool

    func matches(_ app: ApplicationInfo, _ snapshot: WindowSnapshot) -> Bool {
        app.pid == pid && app.bundleID == bundleID && app.launched == launched && launched != 0
            && !snapshot.fullscreen && parked.approximatelyEquals(snapshot.rect, tolerance: 3)
            && (!minimized || snapshot.minimized)
    }
}

struct RecoveryJournal: Sendable {
    let url: URL

    func read() -> [ParkedFrame] {
        guard let data = try? Data(contentsOf: url), data.count <= 1_048_576 else { return [] }
        return (try? JSONDecoder().decode([ParkedFrame].self, from: data)) ?? []
    }

    func save(_ frames: [ParkedFrame]) throws {
        if frames.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            return
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(frames).write(to: url, options: [.atomic])
    }
}
