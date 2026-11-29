import Foundation

/// Commands Kairo can recognise by purpose, so a rule can say "approve test runs"
/// without listing every runner.
public enum CommandCategory: String, Codable, Sendable, CaseIterable {
    case tests
    case build
    case lint
    case readOnly = "read_only"

    public var label: String {
        switch self {
        case .tests: "test runs"
        case .build: "builds"
        case .lint: "lint and type checks"
        case .readOnly: "read-only commands"
        }
    }
}

public enum Safety {
    /// Deleting data, spending money, messaging real people. These never climb past
    /// drafts on the autonomy ladder, and no category rule approves them.
    public static func isDestructive(tool: String?, command: String?, text: String? = nil) -> Bool {
        let tool = tool ?? ""
        if tool.hasPrefix("mcp__") {
            let t = tool.lowercased()
            let verbs = ["delete", "remove", "drop", "destroy", "truncate", "send", "post_message", "reply", "email",
                         "pay", "purchase", "charge", "transfer", "refund", "buy", "book", "publish", "merge"]
            if verbs.contains(where: { t.contains($0) }) { return true }
        }
        let hay = [command, text].compactMap { $0 }.joined(separator: "\n")
        guard !hay.isEmpty else { return false }
        for p in destructivePatterns where p.firstMatch(in: hay, range: NSRange(hay.startIndex..., in: hay)) != nil {
            return true
        }
        return false
    }

    private static let destructivePatterns: [NSRegularExpression] = [
        #"(^|[\s;&|(])rm(\s|$)"#,
        #"(^|[\s;&|(])(rmdir|shred|unlink)\s"#,
        #"\bgit\s+push\b[^\n]*(--force|\s-f\b|--delete|\s:\S)"#,
        #"\bgit\s+reset\s+--hard"#,
        #"\bgit\s+clean\s+-\w*f"#,
        #"\bgit\s+branch\s+-D\b"#,
        #"\bgit\s+checkout\s+--\s"#,
        #"\b(drop|truncate)\s+(table|database|schema)\b"#,
        // Asks arrive as prose ("Drop the users table and reseed?"), not only as SQL.
        #"\b(drop|truncate|wipe|erase|purge|destroy|delete)\b[^\n]{0,40}\b(table|tables|database|db|schema|collection|bucket|records|rows|data|branch|repo|repository|backups?)\b"#,
        #"\bdelete\s+from\b"#,
        #"\bdd\s+if="#,
        #"\bmkfs\b"#,
        #"\bmigrate\s+reset\b"#,
        #"\bdb\s+(reset|drop)\b"#,
        #"\bkubectl\s+delete\b"#,
        #"\bterraform\s+(destroy|apply)\b"#,
        #"\bgh\s+repo\s+delete\b"#,
        #"\bgh\s+(issue|pr)\s+(comment|create|close|merge|review)\b"#,
        #"\bvercel\s+(rm|remove)\b"#,
        #"\b(npm|pnpm|yarn|cargo)\s+publish\b"#,
        #"\baws\s+\S+\s+(rm|delete\S*|terminate\S*)\b"#,
        #"\bstripe\s"#,
        #"\b(purchase|pay|charge|refund|transfer money|buy)\b"#,
        #"\bosascript\b[^\n]*(Messages|Mail)"#,
        #"\b(send|post)\b[^\n]{0,40}\b(email|e-mail|message|imessage|sms|text|slack|tweet|dm)\b"#,
        #"\b(book|reserve|confirm)\b[^\n]{0,40}\b(table|dinner|lunch|reservation|flight|hotel|ticket)\b"#,
    ].map { try! NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    /// Splits a shell command into simple commands on `&&`, `||`, `;`, `|` and newlines.
    public static func segments(_ command: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var quote: Character?
        let chars = Array(command)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if let q = quote {
                cur.append(c)
                if c == q { quote = nil }
            } else if c == "'" || c == "\"" {
                quote = c
                cur.append(c)
            } else if c == ";" || c == "\n" || c == "|" || c == "&" {
                if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur.trimmingCharacters(in: .whitespaces)) }
                cur = ""
                if i + 1 < chars.count, chars[i + 1] == c { i += 1 }
            } else {
                cur.append(c)
            }
            i += 1
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur.trimmingCharacters(in: .whitespaces)) }
        return out
    }

    /// The category of a whole command line: every segment must belong to it
    /// (a leading `cd` or env assignment is allowed), so `npm test && rm -rf x` is not a test run.
    public static func category(of command: String) -> CommandCategory? {
        let segs = segments(command).filter { !isNeutral($0) }
        guard !segs.isEmpty else { return nil }
        let cats = segs.map(categoryOfSegment)
        guard let first = cats.first, let c = first, cats.allSatisfy({ $0 == c }) else { return nil }
        if isDestructive(tool: "Bash", command: command) { return nil }
        return c
    }

    private static func isNeutral(_ seg: String) -> Bool {
        let s = seg.trimmingCharacters(in: .whitespaces)
        return s.hasPrefix("cd ") || s == "cd" || s.range(of: #"^[A-Z_][A-Z0-9_]*=\S*$"#, options: .regularExpression) != nil
    }

    private static func categoryOfSegment(_ seg: String) -> CommandCategory? {
        var s = seg.trimmingCharacters(in: .whitespaces)
        while let r = s.range(of: #"^[A-Z_][A-Z0-9_]*=\S*\s+"#, options: .regularExpression) { s.removeSubrange(r) }
        for (cat, pats) in categoryPatterns {
            for p in pats where p.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil { return cat }
        }
        return nil
    }

    private static let categoryPatterns: [(CommandCategory, [NSRegularExpression])] = [
        (.tests, [
            #"^(npm|pnpm|yarn|bun)\s+(run\s+)?test(:\S+)?(\s|$)"#,
            #"^(npx|bunx|pnpm\s+exec)\s+(jest|vitest|playwright\s+test|mocha|ava)(\s|$)"#,
            #"^(jest|vitest|pytest|mocha|rspec|phpunit)(\s|$)"#,
            #"^python3?\s+-m\s+(pytest|unittest)(\s|$)"#,
            #"^(swift|cargo|go|deno|mix|dotnet)\s+test(\s|$)"#,
            #"^(make|just)\s+test(\S*)?(\s|$)"#,
            #"^xcodebuild\s.*\btest\b"#,
            #"^(bundle\s+exec\s+)?(rake|rails)\s+(test|spec)(\s|$)"#,
            #"^gradle(w)?\s+test(\s|$)|^\./gradlew\s+test(\s|$)"#,
        ]),
        (.build, [
            #"^(npm|pnpm|yarn|bun)\s+(run\s+)?build(\s|$)"#,
            #"^(swift|cargo|go)\s+build(\s|$)"#,
            #"^(make|just)\s+build(\s|$)|^(make|just)$"#,
            #"^(tsc|next\s+build)(\s|$)|^npx\s+(tsc|next\s+build)(\s|$)"#,
            #"^xcodebuild\s.*\bbuild\b"#,
        ]),
        (.lint, [
            #"^(npm|pnpm|yarn|bun)\s+(run\s+)?(lint|typecheck|check|format:check)(\s|$)"#,
            #"^(npx\s+)?(eslint|biome|prettier\s+--check|tsc\s+--noEmit|ruff|mypy|swiftlint|golangci-lint)(\s|$)"#,
            #"^cargo\s+(clippy|fmt\s+--check)(\s|$)"#,
        ]),
        (.readOnly, [
            #"^git\s+(status|diff|log|show|branch|rev-parse|remote\s+-v|blame)(\s|$)"#,
            #"^(ls|pwd|cat|head|tail|wc|which|echo|rg|grep|find|tree|file|stat|du|df)(\s|$)"#,
        ]),
    ].map { cat, pats in (cat, pats.map { try! NSRegularExpression(pattern: $0, options: []) }) }
}

public enum RuleAction: String, Codable, Sendable, CaseIterable {
    case approve
    case deny
    case answer
    case proceed
    case hold
    case brief

    public var label: String {
        switch self {
        case .approve: "Approve"
        case .deny: "Deny"
        case .answer: "Answer"
        case .proceed: "Let it proceed on its guess"
        case .hold: "Always hold"
        case .brief: "Save for the briefing"
        }
    }
}

/// A pre-answer the user wrote: step 2 of the autonomy ladder.
public struct Rule: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var action: RuleAction
    public var answer: String?
    /// Agent kind (`claude-code`) or a case-insensitive substring of the agent name. Nil matches any agent.
    public var agent: String?
    /// Repository path or folder name. Nil matches any repository.
    public var repo: String?
    public var tool: String?
    public var category: CommandCategory?
    /// Glob (`*` and `?`) over the command or question.
    public var pattern: String?
    public var enabled: Bool
    public var hits: Int
    public var createdAt: Date

    public init(id: String = "r_" + UUID().uuidString.prefix(6).lowercased(), action: RuleAction, answer: String? = nil,
                agent: String? = nil, repo: String? = nil, tool: String? = nil, category: CommandCategory? = nil,
                pattern: String? = nil, enabled: Bool = true, createdAt: Date = Date()) {
        self.id = id
        self.action = action
        self.answer = answer
        self.agent = agent
        self.repo = repo
        self.tool = tool
        self.category = category
        self.pattern = pattern
        self.enabled = enabled
        self.hits = 0
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "r_" + UUID().uuidString.prefix(6).lowercased()
        action = try c.decode(RuleAction.self, forKey: .action)
        answer = try c.decodeIfPresent(String.self, forKey: .answer)
        agent = try c.decodeIfPresent(String.self, forKey: .agent)
        repo = try c.decodeIfPresent(String.self, forKey: .repo)
        tool = try c.decodeIfPresent(String.self, forKey: .tool)
        category = try c.decodeIfPresent(CommandCategory.self, forKey: .category)
        pattern = try c.decodeIfPresent(String.self, forKey: .pattern)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        hits = try c.decodeIfPresent(Int.self, forKey: .hits) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    /// "Approve test runs in api", in the PRD's own phrasing.
    public var sentence: String {
        var s = action.label
        if let category { s += " " + category.label }
        else if let pattern { s += " `\(pattern)`" }
        else if let tool { s += " \(tool) calls" }
        else { s += " everything" }
        if let answer, action == .answer { s += " with “\(answer)”" }
        if let agent { s += " from \(agent)" }
        if let repo { s += " in \(URL(fileURLWithPath: repo).lastPathComponent)" }
        return s
    }

    public func matches(_ t: AgentThread) -> Bool {
        guard enabled, let ask = t.ask else { return false }
        switch action {
        case .approve, .deny: guard ask.kind == .permission else { return false }
        case .answer, .proceed: guard ask.kind != .permission else { return false }
        case .hold, .brief: break
        }
        if action == .proceed, ask.bestGuess == nil { return false }
        if let agent {
            let a = agent.lowercased()
            guard t.agent.kind.rawValue == a || t.agent.name.lowercased().contains(a) else { return false }
        }
        if let repo {
            guard let cwd = t.cwd else { return false }
            let root = Repo.root(of: cwd) ?? cwd
            let want = (repo as NSString).expandingTildeInPath
            let ok = want.hasPrefix("/") ? (root == want || root.hasPrefix(want + "/") || cwd.hasPrefix(want))
                                         : URL(fileURLWithPath: root).lastPathComponent.lowercased() == want.lowercased()
            guard ok else { return false }
        }
        if let tool, (ask.tool ?? "").lowercased() != tool.lowercased() { return false }
        let subject = ask.command ?? ask.question
        if let category {
            guard ask.tool == nil || ask.tool == "Bash" || ask.tool == "shell" || ask.tool == "exec_command",
                  Safety.category(of: subject) == category else { return false }
        }
        if let pattern, !Rule.glob(pattern, subject) { return false }
        // A rule that names nothing in particular never approves a destructive action.
        if action == .approve, ask.destructive, pattern == nil { return false }
        return true
    }

    public static func glob(_ pattern: String, _ text: String) -> Bool {
        var re = "^"
        for ch in pattern {
            switch ch {
            case "*": re += ".*"
            case "?": re += "."
            default: re += NSRegularExpression.escapedPattern(for: String(ch))
            }
        }
        re += "$"
        return text.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
