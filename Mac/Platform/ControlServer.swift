import Darwin
import Foundation

/// One UTF-8 command per local connection. EOF terminates the request,
/// a JSON object and EOF terminate the reply. No shell or network listener.
@MainActor
final class ControlServer {
    typealias Handler = @MainActor @Sendable (String) -> String
    private var source: DispatchSourceRead?
    let subscriptions = Subscriptions()

    func start(directory: URL, handler: @escaping Handler) throws {
        guard source == nil else { return }
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var info = stat()
        guard lstat(directory.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
            info.st_uid == geteuid(), info.st_mode & 0o077 == 0
        else { throw SettingsError("The control socket needs a private folder owned by this account.") }
        let path = directory.appendingPathComponent("control.sock").path
        let listener = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listener >= 0 else { throw POSIXError(.ENOTSOCK) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let utf8 = path.utf8CString
        guard utf8.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            close(listener)
            throw POSIXError(.ENAMETOOLONG)
        }
        withUnsafeMutableBytes(of: &address.sun_path) { pointer in
            utf8.withUnsafeBytes { pointer.copyBytes(from: $0) }
        }
        let lock = open(
            directory.appendingPathComponent("control.lock").path,
            O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            if lock >= 0 { close(lock) }
            close(listener)
            throw SettingsError("Another Raktile instance is already running.")
        }
        do {
            if lstat(path, &info) == 0 {
                guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == geteuid(), unlink(path) == 0 else {
                    throw SettingsError("A different file occupies the control socket path.")
                }
            }
            let length = socklen_t(address.sun_len)
            let bound = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(listener, $0, length) }
            }
            guard bound == 0, chmod(path, 0o600) == 0, listen(listener, 8) == 0,
                fcntl(listener, F_SETFL, O_NONBLOCK) == 0
            else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        } catch {
            close(listener)
            close(lock)
            throw error
        }
        let work = DispatchQueue(label: "Raktile.control", qos: .userInitiated)
        let source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: work)
        let slots = DispatchSemaphore(value: 4)
        let hub = subscriptions
        source.setEventHandler { @Sendable in
            let client = accept(listener, nil, nil)
            guard client >= 0 else { return }
            var peer: uid_t = 0
            var group: gid_t = 0
            guard getpeereid(client, &peer, &group) == 0, peer == geteuid(),
                slots.wait(timeout: .now()) == .success
            else {
                close(client)
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                defer { slots.signal() }
                Self.handle(client, hub: hub, handler: handler)
            }
        }
        source.setCancelHandler { @Sendable in
            close(listener)
            unlink(path)
            close(lock)
        }
        self.source = source
        source.resume()
    }

    func stop() {
        subscriptions.stop()
        source?.cancel()
        source = nil
    }

    private nonisolated static func handle(_ client: Int32, hub: Subscriptions, handler: @escaping Handler) {
        var transferred = false
        defer { if !transferred { close(client) } }
        var one: Int32 = 1
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        _ = fcntl(client, F_SETFL, 0)
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout.size(ofValue: one)))
        for opt in [SO_RCVTIMEO, SO_SNDTIMEO] {
            setsockopt(client, SOL_SOCKET, opt, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout)))
        }
        let start = DispatchTime.now().uptimeNanoseconds
        var request = [UInt8]()
        var buffer = [UInt8](repeating: 0, count: 4097)
        while request.count <= 65536 {
            let count = recv(client, &buffer, buffer.count, 0)
            if count == 0 { break }
            guard count > 0, DispatchTime.now().uptimeNanoseconds - start < 2_000_000_000 else { return }
            request.append(contentsOf: buffer.prefix(count))
            if request.last == 10 {
                request.removeLast()
                break
            }
        }
        guard (1...65536).contains(request.count), let command = String(bytes: request, encoding: .utf8),
            !command.contains("\0")
        else { return }
        if command == "subscribe" || command.hasPrefix("subscribe ") {
            transferred = DispatchQueue.main.sync { hub.attach(fd: client, request: command) }
            return
        }
        guard command.hasPrefix("{") || command.utf8.count <= 4096 else { return }
        let response = DispatchQueue.main.sync { handler(command) } + "\n"
        let bytes = Array(response.utf8)
        bytes.withUnsafeBytes { data in
            guard let base = data.baseAddress else { return }
            var offset = 0
            while offset < data.count {
                let n = send(client, base.advanced(by: offset), data.count - offset, 0)
                guard n > 0 else { return }
                offset += n
            }
        }
    }
}
