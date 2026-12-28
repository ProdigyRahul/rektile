import Foundation
import os

/// Bounds only. No titles, document paths, screenshots or window contents.
/// PID plus process launch time prevents matching an unrelated future app.
struct ParkedFrame: Decodable, Equatable, Sendable {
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

extension ParkedFrame {
    /// Append the JSON that `Decodable` reads back. A workspace switch
    /// waits for this record, so it does not go through a general encoder.
    fileprivate func write(to text: inout String) throws {
        let numbers = [
            original.minX, original.minY, original.width, original.height,
            parked.minX, parked.minY, parked.width, parked.height, launched,
        ]
        guard numbers.allSatisfy(\.isFinite) else { throw POSIXError(.EINVAL) }
        func list(_ rect: CGRect) -> String {
            "[[\(rect.origin.x),\(rect.origin.y)],[\(rect.size.width),\(rect.size.height)]]"
        }
        text += "{\"pid\":\(pid),\"launched\":\(launched),\"bundleID\":\""
        for scalar in bundleID.unicodeScalars {
            switch scalar {
            case "\"": text += "\\\""
            case "\\": text += "\\\\"
            case "\0"..<" ": text += String(format: "\\u%04x", scalar.value)
            default: text.unicodeScalars.append(scalar)
            }
        }
        text += "\",\"original\":\(list(original)),\"parked\":\(list(parked)),\"minimized\":\(minimized)}"
    }
}

/// Remembers where parked windows belong if Rektile stops unexpectedly.
/// The windows only exist until the Mac restarts, so a record must survive
/// a crash of this process but does not need to reach the disk first. Each
/// save is one write to an open file, padded over the previous record.
/// Replacing the file instead held up every workspace switch by over 1 ms.
final class RecoveryJournal: Sendable {
    let url: URL
    private let file = OSAllocatedUnfairLock<Int32>(initialState: -1)

    init(url: URL) { self.url = url }

    deinit {
        file.withLock { if $0 >= 0 { close($0) } }
    }

    func read() -> [ParkedFrame] {
        guard let data = try? Data(contentsOf: url), data.count <= 1_048_576 else { return [] }
        return (try? JSONDecoder().decode([ParkedFrame].self, from: data)) ?? []
    }

    func save(_ frames: [ParkedFrame]) throws {
        var text = "["
        for (index, frame) in frames.enumerated() {
            if index > 0 { text += "," }
            try frame.write(to: &text)
        }
        text += "]"
        let record = Array(text.utf8)
        try file.withLock { descriptor in
            if Self.size(of: descriptor, at: url) == nil {
                if descriptor >= 0 { close(descriptor) }
                descriptor = -1
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700])
                descriptor = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
            }
            guard descriptor >= 0, let size = Self.size(of: descriptor, at: url) else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            // JSON allows trailing spaces. Cover a longer earlier record in
            // the same write so no reader can see parts of both.
            let padding = max(0, size - record.count)
            let bytes = record + repeatElement(UInt8(ascii: " "), count: padding)
            guard pwrite(descriptor, bytes, bytes.count, 0) == bytes.count else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }

    /// Nothing is parked and no more windows are being managed.
    func remove() {
        file.withLock { descriptor in
            if descriptor >= 0 { close(descriptor) }
            descriptor = -1
            unlink(url.path)
        }
    }

    /// The length of the open file, or nil if the path no longer leads to it.
    private static func size(of descriptor: Int32, at url: URL) -> Int? {
        var opened = stat()
        var current = stat()
        guard descriptor >= 0, fstat(descriptor, &opened) == 0, stat(url.path, &current) == 0,
            opened.st_dev == current.st_dev, opened.st_ino == current.st_ino
        else { return nil }
        return Int(opened.st_size)
    }
}
