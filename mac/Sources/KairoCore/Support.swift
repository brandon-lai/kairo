import Foundation

public enum KairoPaths {
    public static var home: URL {
        if let h = ProcessInfo.processInfo.environment["KAIRO_HOME"], !h.isEmpty {
            return URL(fileURLWithPath: (h as NSString).expandingTildeInPath, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Kairo", isDirectory: true)
    }

    /// `sun_path` holds 104 bytes on macOS; fall back to /tmp for very long home paths.
    public static var socket: String {
        let p = home.appendingPathComponent("kairo.sock").path
        if p.utf8.count < 100 { return p }
        return "/tmp/kairo-\(getuid()).sock"
    }

    public static var database: URL { home.appendingPathComponent("kairo.sqlite") }

    public static func ensureHome() throws {
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }
}

public enum Repo {
    private static var cache: [String: String?] = [:]
    private static let lock = NSLock()

    /// The git root containing `path`, or nil.
    public static func root(of path: String) -> String? {
        let start = (path as NSString).expandingTildeInPath
        lock.lock()
        if let hit = cache[start] { lock.unlock(); return hit }
        lock.unlock()
        var url = URL(fileURLWithPath: start).standardizedFileURL
        var found: String?
        while url.path != "/" {
            if FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path) {
                found = url.path
                break
            }
            url.deleteLastPathComponent()
        }
        lock.lock()
        cache[start] = found
        lock.unlock()
        return found
    }

    public static func name(of path: String) -> String {
        URL(fileURLWithPath: root(of: path) ?? path).lastPathComponent
    }

    /// Whether a thread's working directory is the repository the user is in now.
    /// Matches on the repo path when known, else on the repo folder name appearing
    /// as a word in the focused window title (editors and terminals put it there).
    public static func matches(cwd: String?, context: WorkContext) -> Bool {
        guard let cwd, !cwd.isEmpty else { return false }
        let mine = root(of: cwd) ?? cwd
        if let repo = context.repo, !repo.isEmpty {
            let theirs = root(of: repo) ?? repo
            if theirs == mine || mine.hasPrefix(theirs + "/") || theirs.hasPrefix(mine + "/") { return true }
        }
        let name = URL(fileURLWithPath: mine).lastPathComponent.lowercased()
        guard name.count >= 3 else { return false }
        for hay in [context.windowTitle, context.task].compactMap({ $0?.lowercased() }) {
            let words = hay.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == ".") })
            if words.contains(where: { $0 == name }) { return true }
        }
        return false
    }
}

public enum KairoJSON {
    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer()
            try c.encode(iso.string(from: date))
        }
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    public static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            if let n = try? c.decode(Double.self) { return Date(timeIntervalSince1970: n) }
            let s = try c.decode(String.self)
            if let d = iso.date(from: s) ?? isoPlain.date(from: s) { return d }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unreadable date \(s)")
        }
        return d
    }()

    nonisolated(unsafe) public static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    nonisolated(unsafe) public static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public static func line<T: Encodable>(_ value: T) -> Data {
        var d = (try? encoder.encode(value)) ?? Data("{}".utf8)
        d.append(0x0A)
        return d
    }

    public static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    public static func string(_ object: Any) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let d = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        else { return "{}" }
        return String(decoding: d, as: UTF8.self)
    }
}

public enum Format {
    /// "19 min", "1 h 5 min", "40 s".
    public static func duration(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s < 60 { return "\(max(s, 0)) s" }
        let m = s / 60
        if m < 60 { return "\(m) min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h) h" : "\(h) h \(r) min"
    }

    /// "5pm", "7:30pm".
    public static func clock(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        let h24 = c.hour ?? 0, m = c.minute ?? 0
        let h = h24 % 12 == 0 ? 12 : h24 % 12
        let suffix = h24 < 12 ? "am" : "pm"
        return m == 0 ? "\(h)\(suffix)" : String(format: "%d:%02d%@", h, m, suffix)
    }

    public static func clip(_ s: String, _ n: Int) -> String {
        let one = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if one.count <= n { return one }
        let idx = one.index(one.startIndex, offsetBy: n - 1)
        return String(one[..<idx]).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// First sentence or line of an agent message.
    public static func firstSentence(_ s: String, max n: Int = 90) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = trimmed.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? trimmed
        let stripped = line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "#", with: "")
            .trimmingCharacters(in: .whitespaces)
        if let r = stripped.range(of: ". ") { return clip(String(stripped[..<r.lowerBound]) + ".", n) }
        return clip(stripped, n)
    }
}
