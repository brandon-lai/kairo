import Foundation

public enum Wire {
    public static let version = "0.1.0"

    /// What the `kairo hook` relay prints on stdout for an agent's hook runner.
    /// Empty means "no decision": the agent's own prompt takes over.
    public static func hookStdout(_ reply: AgentReply, event: String, source: AgentKind) -> String {
        switch (event, reply) {
        case ("PermissionRequest", .allow):
            return KairoJSON.string(["hookSpecificOutput": ["hookEventName": "PermissionRequest",
                                                            "decision": ["behavior": "allow"]]])
        case ("PermissionRequest", .deny(let message)):
            return KairoJSON.string(["hookSpecificOutput": ["hookEventName": "PermissionRequest",
                                                            "decision": ["behavior": "deny", "message": message]]])
        case ("Stop", .continueWith(let text)):
            return stopContinue(text, source: source)
        case ("Stop", .answer(let text, _)):
            return stopContinue("The user replied from Kairo: \(text)", source: source)
        case ("Stop", _), ("SubagentStop", _):
            // Codex treats an empty or plain-text Stop reply as invalid; an empty object means "stop normally".
            return source == .codex ? "{}" : ""
        default:
            return ""
        }
    }

    private static func stopContinue(_ text: String, source: AgentKind) -> String {
        if source == .codex {
            // Codex turns a blocked stop's reason into the next prompt.
            return KairoJSON.string(["decision": "block", "reason": text])
        }
        return KairoJSON.string(["hookSpecificOutput": ["hookEventName": "Stop", "additionalContext": text]])
    }

    /// The reply to an `ask` call, in the protocol's three outcomes.
    public static func askReply(_ reply: AgentReply, thread: String) -> [String: Any] {
        var out: [String: Any] = ["ok": true, "thread": thread]
        switch reply {
        case .answer(let text, let source):
            out["reply"] = "answer"
            out["answer"] = text
            out["source"] = source.rawValue
        case .allow:
            out["reply"] = "answer"; out["answer"] = "Yes"; out["source"] = ResolvedBy.you.rawValue
        case .deny(let m):
            out["reply"] = "answer"; out["answer"] = "No. \(m)"; out["source"] = ResolvedBy.you.rawValue
        case .continueWith(let text):
            out["reply"] = "answer"; out["answer"] = text; out["source"] = ResolvedBy.you.rawValue
        case .proceedOnGuess:
            out["reply"] = "proceed_on_guess"
            out["note"] = "Go ahead on your best guess. Kairo confirms with the user at their next break; call report_status to pick up a correction."
        case .wait, .passthrough:
            out["reply"] = "wait"
            out["note"] = "Queued for the user's next break. Poll with ask(thread_id) or keep working on something else."
        }
        return out
    }

    public static func messages(_ m: [AgentMessage]) -> [[String: Any]] {
        m.map { ["thread": $0.thread, "text": $0.text, "at": KairoJSON.iso.string(from: $0.at)] }
    }

    /// A command the user's shell just finished, as a breakpoint. Only successful
    /// commits and test runs count.
    public static func breakpoint(after command: String, status: Int) -> Breakpoint? {
        guard status == 0 else { return nil }
        let c = command.trimmingCharacters(in: .whitespaces)
        let commit = #"(^|[;&|]\s*)(git\s+((-[Cc]|--git-dir|--work-tree)\s+\S+\s+|-\S+\s+)*(commit|ci)\b|gc(a|am|amsg|msg|m|v)?(\s|$)|jj\s+(commit|describe)\b)"#
        if c.range(of: commit, options: .regularExpression) != nil { return .commit }
        if Safety.segments(c).contains(where: { Safety.category(of: $0) == .tests }) { return .testsPassed }
        return nil
    }

    /// Decodes a snake_case JSON object into a Codable request.
    public static func decode<T: Decodable>(_ type: T.Type, _ any: Any?) -> T? {
        guard let any, JSONSerialization.isValidJSONObject(any),
              let d = try? JSONSerialization.data(withJSONObject: any) else { return nil }
        return try? KairoJSON.decoder.decode(T.self, from: d)
    }

    public static func encode<T: Encodable>(_ v: T) -> Any {
        guard let d = try? KairoJSON.encoder.encode(v) else { return NSNull() }
        return (try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed])) ?? NSNull()
    }

    /// "10m", "90s", "2h", "5pm", "17:30", or ISO 8601.
    public static func parseDeadline(_ s: String, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let t = s.trimmingCharacters(in: .whitespaces).lowercased()
        func groups(_ pattern: String) -> [String?]? {
            guard let re = try? NSRegularExpression(pattern: pattern),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } }
        }
        if let g = groups(#"^(\d+(?:\.\d+)?)\s*(s|sec|secs|m|min|mins|h|hr|hrs)$"#), let n = Double(g[1] ?? "") {
            let unit = g[2] ?? "m"
            let mult: Double = unit.hasPrefix("h") ? 3600 : unit.hasPrefix("s") ? 1 : 60
            return now.addingTimeInterval(n * mult)
        }
        if let g = groups(#"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$"#), var h = Int(g[1] ?? "") {
            let m = Int(g[2] ?? "0") ?? 0
            if g[3] == "pm", h < 12 { h += 12 }
            if g[3] == "am", h == 12 { h = 0 }
            guard h < 24, m < 60, g[2] != nil || g[3] != nil else { return nil }
            var d = calendar.date(bySettingHour: h, minute: m, second: 0, of: now) ?? now
            if d < now { d = calendar.date(byAdding: .day, value: 1, to: d) ?? d }
            return d
        }
        return KairoJSON.iso.date(from: s) ?? KairoJSON.isoPlain.date(from: s)
    }
}
