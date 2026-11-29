import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum StoreError: Error, CustomStringConvertible {
    case open(String), exec(String)
    public var description: String {
        switch self {
        case .open(let m): "Couldn't open the Kairo database: \(m)"
        case .exec(let m): "Database error: \(m)"
        }
    }
}

/// Local-only persistence: threads, the decision log, and small config blobs.
/// Nothing here leaves the Mac.
public final class Store {
    private var db: OpaquePointer?
    private let lock = NSLock()

    public init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) != SQLITE_OK {
            throw StoreError.open(String(cString: sqlite3_errmsg(db)))
        }
        try exec("""
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        CREATE TABLE IF NOT EXISTS threads (id TEXT PRIMARY KEY, json TEXT NOT NULL, updated REAL NOT NULL);
        CREATE INDEX IF NOT EXISTS threads_updated ON threads(updated);
        CREATE TABLE IF NOT EXISTS log (id INTEGER PRIMARY KEY AUTOINCREMENT, at REAL NOT NULL, kind TEXT NOT NULL, json TEXT NOT NULL);
        CREATE INDEX IF NOT EXISTS log_at ON log(at);
        CREATE TABLE IF NOT EXISTS kv (key TEXT PRIMARY KEY, json TEXT NOT NULL);
        """)
        chmod(url.path, 0o600)
    }

    deinit { sqlite3_close(db) }

    private func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
            let m = err.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(err)
            throw StoreError.exec(m)
        }
    }

    private func run(_ sql: String, _ binds: [Any?], row: ((OpaquePointer) -> Void)? = nil) {
        lock.lock(); defer { lock.unlock() }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        for (i, b) in binds.enumerated() {
            let idx = Int32(i + 1)
            switch b {
            case let s as String: sqlite3_bind_text(stmt, idx, s, -1, SQLITE_TRANSIENT)
            case let d as Double: sqlite3_bind_double(stmt, idx, d)
            case let n as Int: sqlite3_bind_int64(stmt, idx, Int64(n))
            default: sqlite3_bind_null(stmt, idx)
            }
        }
        while sqlite3_step(stmt) == SQLITE_ROW { row?(stmt!) }
    }

    private static func text(_ s: OpaquePointer, _ i: Int32) -> String {
        sqlite3_column_text(s, i).map { String(cString: $0) } ?? ""
    }

    private func encode<T: Encodable>(_ v: T) -> String {
        String(decoding: (try? KairoJSON.encoder.encode(v)) ?? Data("null".utf8), as: UTF8.self)
    }

    // MARK: Threads

    public func save(_ t: AgentThread) {
        run("INSERT INTO threads(id, json, updated) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET json=excluded.json, updated=excluded.updated",
            [t.id, encode(t), t.updatedAt.timeIntervalSince1970])
    }

    public func threads(since: Date) -> [AgentThread] {
        var out: [AgentThread] = []
        run("SELECT json FROM threads WHERE updated >= ? ORDER BY updated", [since.timeIntervalSince1970]) { s in
            if let t = try? KairoJSON.decoder.decode(AgentThread.self, from: Data(Self.text(s, 0).utf8)) { out.append(t) }
        }
        return out
    }

    public func thread(_ id: String) -> AgentThread? {
        var out: AgentThread?
        run("SELECT json FROM threads WHERE id = ?", [id]) { s in
            out = try? KairoJSON.decoder.decode(AgentThread.self, from: Data(Self.text(s, 0).utf8))
        }
        return out
    }

    // MARK: Log

    public func append(_ e: LogEntry) {
        run("INSERT INTO log(at, kind, json) VALUES(?,?,?)", [e.at.timeIntervalSince1970, e.kind.rawValue, encode(e)])
    }

    public func log(since: Date = .distantPast, limit: Int = 10_000) -> [LogEntry] {
        var out: [LogEntry] = []
        run("SELECT json FROM (SELECT id, json FROM log WHERE at >= ? ORDER BY id DESC LIMIT ?) ORDER BY id",
            [since.timeIntervalSince1970, limit]) { s in
            if let e = try? KairoJSON.decoder.decode(LogEntry.self, from: Data(Self.text(s, 0).utf8)) { out.append(e) }
        }
        return out
    }

    // MARK: Key-value

    public func put<T: Encodable>(_ key: String, _ value: T) {
        run("INSERT INTO kv(key, json) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET json=excluded.json", [key, encode(value)])
    }

    public func get<T: Decodable>(_ key: String, as: T.Type = T.self) -> T? {
        var out: T?
        run("SELECT json FROM kv WHERE key = ?", [key]) { s in
            out = try? KairoJSON.decoder.decode(T.self, from: Data(Self.text(s, 0).utf8))
        }
        return out
    }

    /// Keeps the database small: threads and log older than `days` go.
    public func prune(olderThan days: Double, now: Date = Date()) {
        let cut = now.addingTimeInterval(-days * 86_400).timeIntervalSince1970
        run("DELETE FROM threads WHERE updated < ?", [cut])
        run("DELETE FROM log WHERE at < ?", [cut])
    }

    /// Everything Kairo stored, for the "Delete my data" button.
    public func wipe() {
        run("DELETE FROM threads", [])
        run("DELETE FROM log", [])
        run("DELETE FROM kv", [])
    }
}
