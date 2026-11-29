import Foundation

public enum SocketError: Error, CustomStringConvertible {
    case notRunning
    case timeout
    case io(String)

    public var description: String {
        switch self {
        case .notRunning: "Kairo isn't running. Open Kairo.app, or run `kairo serve`."
        case .timeout: "Kairo didn't answer in time."
        case .io(let m): m
        }
    }
}

/// One client on the Unix socket. Requests and replies are newline-delimited JSON;
/// a reply can be deferred (a held hook keeps its connection open until answered).
public final class Connection {
    public let id: Int
    fileprivate let fd: Int32
    fileprivate var source: DispatchSourceRead?
    fileprivate var buffer = Data()
    public private(set) var closed = false
    public var onClose: [() -> Void] = []

    fileprivate init(id: Int, fd: Int32) {
        self.id = id
        self.fd = fd
    }

    public func send(_ object: [String: Any]) {
        guard !closed else { return }
        var data = Data(KairoJSON.string(object).utf8)
        data.append(0x0A)
        data.withUnsafeBytes { raw in
            var off = 0
            while off < raw.count {
                let n = write(fd, raw.baseAddress! + off, raw.count - off)
                if n > 0 { off += n; continue }
                if n < 0 && (errno == EAGAIN || errno == EINTR) {
                    var p = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                    _ = poll(&p, 1, 1000)
                    continue
                }
                break
            }
        }
    }

    fileprivate func finish() {
        guard !closed else { return }
        closed = true
        source?.cancel()
        source = nil
        let handlers = onClose
        onClose = []
        handlers.forEach { $0() }
    }
}

public final class SocketServer {
    public typealias Handler = (_ request: [String: Any], _ connection: Connection) -> Void

    public let path: String
    private let queue: DispatchQueue
    private let handler: Handler
    private var listenFD: Int32 = -1
    private var acceptSource: DispatchSourceRead?
    private var connections: [Int: Connection] = [:]
    private var nextId = 1

    public init(path: String, queue: DispatchQueue = .main, handler: @escaping Handler) {
        self.path = path
        self.queue = queue
        self.handler = handler
    }

    public func start() throws {
        signal(SIGPIPE, SIG_IGN)
        // A live server already owns this path: don't steal it.
        if (try? SocketClient.request(["type": "ping"], path: path, timeout: 0.5)) != nil {
            throw SocketError.io("Another Kairo is already listening on \(path).")
        }
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SocketError.io("socket() failed: \(errno)") }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { throw SocketError.io("Socket path too long") }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let ok = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, len) } }
        guard ok == 0 else { close(fd); throw SocketError.io("bind(\(path)) failed: \(String(cString: strerror(errno)))") }
        chmod(path, 0o600)
        guard listen(fd, 32) == 0 else { close(fd); throw SocketError.io("listen() failed") }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        listenFD = fd
        let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        src.setEventHandler { [weak self] in self?.acceptAll() }
        src.setCancelHandler { close(fd) }
        src.resume()
        acceptSource = src
    }

    public func stop() {
        acceptSource?.cancel()
        acceptSource = nil
        for c in connections.values { c.finish() }
        connections = [:]
        unlink(path)
    }

    private func acceptAll() {
        while true {
            let cfd = accept(listenFD, nil, nil)
            if cfd < 0 { return }
            var on: Int32 = 1
            setsockopt(cfd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            _ = fcntl(cfd, F_SETFL, fcntl(cfd, F_GETFL) | O_NONBLOCK)
            let conn = Connection(id: nextId, fd: cfd)
            nextId += 1
            connections[conn.id] = conn
            let src = DispatchSource.makeReadSource(fileDescriptor: cfd, queue: queue)
            src.setEventHandler { [weak self, weak conn] in
                guard let self, let conn else { return }
                self.read(conn)
            }
            src.setCancelHandler { close(cfd) }
            conn.source = src
            src.resume()
        }
    }

    private func read(_ conn: Connection) {
        var chunk = [UInt8](repeating: 0, count: 65_536)
        while true {
            let n = Darwin.read(conn.fd, &chunk, chunk.count)
            if n > 0 {
                conn.buffer.append(contentsOf: chunk[0..<n])
                if conn.buffer.count > 4_000_000 { drop(conn); return }
                continue
            }
            if n == 0 { break }
            if errno == EAGAIN || errno == EINTR { flush(conn); return }
            break
        }
        flush(conn)
        drop(conn)
    }

    private func flush(_ conn: Connection) {
        while let nl = conn.buffer.firstIndex(of: 0x0A) {
            let line = conn.buffer[conn.buffer.startIndex..<nl]
            conn.buffer.removeSubrange(conn.buffer.startIndex...nl)
            guard !line.isEmpty else { continue }
            if let obj = KairoJSON.object(Data(line)) {
                handler(obj, conn)
            } else {
                conn.send(["ok": false, "error": "Unreadable request: expected one JSON object per line."])
            }
        }
    }

    private func drop(_ conn: Connection) {
        connections[conn.id] = nil
        conn.finish()
    }
}

public enum SocketClient {
    /// Sends one request and waits for one reply line.
    public static func request(_ object: [String: Any], path: String = KairoPaths.socket,
                               timeout: TimeInterval) throws -> [String: Any] {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SocketError.io("socket() failed") }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { throw SocketError.notRunning }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let rc = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, len) } }
        guard rc == 0 else { throw SocketError.notRunning }

        var out = Data(KairoJSON.string(object).utf8)
        out.append(0x0A)
        let wrote = out.withUnsafeBytes { raw -> Bool in
            var off = 0
            while off < raw.count {
                let n = write(fd, raw.baseAddress! + off, raw.count - off)
                if n <= 0 { return false }
                off += n
            }
            return true
        }
        guard wrote else { throw SocketError.notRunning }

        let deadline = Date().addingTimeInterval(timeout)
        var buf = Data()
        var chunk = [UInt8](repeating: 0, count: 65_536)
        while true {
            let left = deadline.timeIntervalSinceNow
            if left <= 0 { throw SocketError.timeout }
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let r = poll(&p, 1, Int32(min(left, 60) * 1000))
            if r < 0 { if errno == EINTR { continue }; throw SocketError.io("poll failed") }
            if r == 0 { continue }
            let n = read(fd, &chunk, chunk.count)
            if n <= 0 { throw SocketError.io("Kairo closed the connection.") }
            buf.append(contentsOf: chunk[0..<n])
            if let nl = buf.firstIndex(of: 0x0A) {
                guard let obj = KairoJSON.object(buf[buf.startIndex..<nl]) else { throw SocketError.io("Unreadable reply") }
                return obj
            }
        }
    }
}
