import Foundation

/// `kairo mcp`: a stdio MCP server with the two calls of the ask protocol.
/// It holds no state; every call is relayed to the running Kairo over the socket.
public final class MCPServer {
    public typealias Transport = (_ request: [String: Any], _ timeout: TimeInterval) throws -> [String: Any]

    private let transport: Transport
    private let cwd: String
    private let out: (Data) -> Void
    private let lock = NSLock()
    private var clientName = "agent"
    private var agentKind: AgentKind = .other
    private let session = String(UUID().uuidString.prefix(6)).lowercased()

    public static let knownVersions = ["2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"]

    public static let instructions = """
    Kairo is the user's chief of staff for agents. It knows whether they're in deep focus, between tasks, or in a meeting, \
    and it delivers your questions at a good moment. Call report_status when you start, finish or fail a task. \
    When you need the user, call ask instead of stopping to ask them in chat: include your best_guess, and set blocked \
    to false if you can keep going on that guess. Kairo replies with an answer, proceed_on_guess, or wait.
    """

    public init(cwd: String = FileManager.default.currentDirectoryPath,
                transport: @escaping Transport = { try SocketClient.request($0, timeout: $1) },
                out: @escaping (Data) -> Void = { FileHandle.standardOutput.write($0) }) {
        self.cwd = cwd
        self.transport = transport
        self.out = out
    }

    public func run() {
        while let line = readLine(strippingNewline: true) {
            handle(line: Data(line.utf8), async: true)
        }
    }

    /// Handles one JSON-RPC message. With `async`, tool calls run off the reading thread.
    public func handle(line: Data, async: Bool = false) {
        guard let msg = KairoJSON.object(line) else {
            return write(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        }
        let id = msg["id"]
        let method = msg["method"] as? String ?? ""
        let params = msg["params"] as? [String: Any] ?? [:]
        guard let id else { return } // notifications need no reply

        switch method {
        case "initialize":
            if let info = params["clientInfo"] as? [String: Any], let name = info["name"] as? String {
                clientName = name
                let n = name.lowercased()
                agentKind = n.contains("claude") ? .claudeCode : n.contains("codex") ? .codex : .other
            }
            let asked = params["protocolVersion"] as? String ?? ""
            let version = Self.knownVersions.contains(asked) ? asked : Self.knownVersions[2]
            reply(id, ["protocolVersion": version,
                       "capabilities": ["tools": ["listChanged": false]],
                       "serverInfo": ["name": "kairo", "version": Wire.version],
                       "instructions": Self.instructions])
        case "ping":
            reply(id, [:])
        case "tools/list":
            reply(id, ["tools": Self.tools])
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            let work = { [self] in self.reply(id, self.call(name, args)) }
            if async { DispatchQueue.global().async(execute: work) } else { work() }
        default:
            write(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found: \(method)"]])
        }
    }

    private var agent: [String: Any] {
        let repo = Repo.name(of: cwd)
        let label = agentKind == .other ? clientName : agentKind.label
        return ["id": "mcp:\(clientName):\(session)", "name": "\(repo) (\(label))", "kind": agentKind.rawValue]
    }

    func call(_ name: String, _ a: [String: Any]) -> [String: Any] {
        do {
            switch name {
            case "report_status":
                guard let status = a["status"] as? String, ThreadState(rawValue: status) != nil,
                      let title = a["title"] as? String, !title.isEmpty else {
                    return result("report_status needs status (working, needs_you, done or failed) and title.", error: true)
                }
                var report: [String: Any] = ["agent": agent, "status": status, "title": title, "cwd": a["cwd"] as? String ?? cwd]
                for k in ["detail", "topic"] { if let v = a[k] as? String { report[k] = v } }
                if let t = a["thread_id"] as? String { report["thread"] = t }
                if let d = (a["deadline"] as? String).flatMap({ Wire.parseDeadline($0) }) { report["deadline"] = KairoJSON.iso.string(from: d) }
                let r = try transport(["type": "report_status", "report": report], 10)
                guard r["ok"] as? Bool == true else { return result(r["error"] as? String ?? "Kairo refused the report.", error: true) }
                var text = "Reported. Thread \(r["thread"] as? String ?? "")."
                let notes = (r["messages"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
                if !notes.isEmpty { text += "\nMessages from the user via Kairo:\n" + notes.map { "- \($0)" }.joined(separator: "\n") }
                return result(text, structured: r)

            case "ask":
                let thread = a["thread_id"] as? String
                let question = a["question"] as? String ?? ""
                guard thread != nil || !question.isEmpty else { return result("ask needs question (or thread_id to check back).", error: true) }
                let wait = min(600, max(0, (a["wait_seconds"] as? Double) ?? Double(a["wait_seconds"] as? Int ?? 0)))
                var ask: [String: Any] = ["agent": agent, "question": question, "cwd": a["cwd"] as? String ?? cwd, "wait_seconds": wait]
                if let thread { ask["thread"] = thread }
                for k in ["best_guess", "question_type", "topic"] { if let v = a[k] as? String { ask[k] = v } }
                if let b = a["blocked"] as? Bool { ask["blocked"] = b }
                if let o = a["options"] as? [String] { ask["options"] = o }
                if let d = (a["deadline"] as? String).flatMap({ Wire.parseDeadline($0) }) { ask["deadline"] = KairoJSON.iso.string(from: d) }
                let r = try transport(["type": "ask", "ask": ask], wait + 10)
                guard r["ok"] as? Bool == true else { return result(r["error"] as? String ?? "Kairo refused the question.", error: true) }
                return result(Self.describe(r, guess: a["best_guess"] as? String), structured: r)

            default:
                return result("Unknown tool \(name).", error: true)
            }
        } catch SocketError.notRunning {
            return result("Kairo isn't running on this Mac, so ask the user directly.", error: true)
        } catch {
            return result("Kairo couldn't be reached (\(error)). Ask the user directly.", error: true)
        }
    }

    static func describe(_ r: [String: Any], guess: String?) -> String {
        let thread = r["thread"] as? String ?? ""
        var text: String
        switch r["reply"] as? String {
        case "answer":
            let by = r["source"] as? String
            text = "Answer\(by == "you" || by == nil ? " from the user" : by == "rule" ? " from the user's rule" : " from Kairo on the user's behalf"): \(r["answer"] as? String ?? "")"
        case "proceed_on_guess":
            text = "Proceed on your best guess\(guess.map { " (\($0))" } ?? ""). Kairo confirms with the user at their next break; a correction, if any, arrives in a later report_status or ask reply."
        default:
            text = "Queued for the user's next break (thread \(thread)). Work on something that doesn't depend on this, then call ask with thread_id \"\(thread)\" to check back."
        }
        let notes = (r["messages"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
        if !notes.isEmpty { text += "\nMessages from the user via Kairo:\n" + notes.map { "- \($0)" }.joined(separator: "\n") }
        return text
    }

    private func result(_ text: String, structured: [String: Any]? = nil, error: Bool = false) -> [String: Any] {
        var r: [String: Any] = ["content": [["type": "text", "text": text]], "isError": error]
        if let structured { r["structuredContent"] = structured }
        return r
    }

    private func reply(_ id: Any, _ result: [String: Any]) {
        write(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private func write(_ obj: [String: Any]) {
        var d = Data(KairoJSON.string(obj).utf8)
        d.append(0x0A)
        lock.lock(); out(d); lock.unlock()
    }

    public static let tools: [[String: Any]] = [
        [
            "name": "report_status",
            "title": "Report status to Kairo",
            "description": "Tell Kairo what you're doing so the user doesn't have to check on you. Call when you start, finish, fail, or need the user. Kairo puts it on the user's board and briefs them at a good moment.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "status": ["type": "string", "enum": ["working", "needs_you", "done", "failed"]],
                    "title": ["type": "string", "description": "One line, e.g. “Migrating the billing tables”."],
                    "detail": ["type": "string", "description": "Optional longer note shown when the user opens it."],
                    "thread_id": ["type": "string", "description": "Continue an earlier thread instead of starting a new one."],
                    "deadline": ["type": "string", "description": "When this stops being useful: “10m”, “5pm” or ISO 8601."],
                ],
                "required": ["status", "title"],
            ] as [String: Any],
        ],
        [
            "name": "ask",
            "title": "Ask the user through Kairo",
            "description": "Ask the user a question without interrupting their focus. Include your best guess and whether you're blocked. Kairo replies with an answer (from the user, their rules, or their context), proceed_on_guess (keep going; the user confirms later), or wait (queued for their next break; check back with thread_id).",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "question": ["type": "string"],
                    "best_guess": ["type": "string", "description": "What you'd do if you had to decide now."],
                    "blocked": ["type": "boolean", "description": "True if you can't do anything useful until answered. Defaults to true without a best_guess."],
                    "options": ["type": "array", "items": ["type": "string"], "description": "Short choices the user can tap."],
                    "question_type": ["type": "string", "description": "A stable kind for this question, e.g. “naming” or “dependency-upgrade”, so the user can write rules for it."],
                    "deadline": ["type": "string", "description": "When the answer stops being useful: “10m”, “5pm” or ISO 8601. Deadlines can break through focus."],
                    "wait_seconds": ["type": "number", "minimum": 0, "maximum": 600, "description": "Hold the call open up to this long for an answer. Default 0."],
                    "thread_id": ["type": "string", "description": "Check back on an earlier ask."],
                ],
            ] as [String: Any],
        ],
    ]
}
