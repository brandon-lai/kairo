import Foundation

/// One file Kairo would change, shown in full before it is written.
public struct InstallPlan: Sendable {
    public var file: URL
    public var before: String?
    public var after: String
    public var changed: Bool { before != after }
}

/// Adds and removes Kairo's hooks and MCP entry in each agent's own config,
/// idempotently and with a backup. Everything else in those files is left alone.
public enum Installer {
    public static let marker = "kairo hook"
    public static let holding = "Kairo is holding this for your next break. Answer from the notch, or press Esc to answer here."

    struct Event { var name: String; var timeout: Int?; var status: String? }

    static let claudeEvents: [Event] = [
        Event(name: "SessionStart", timeout: 5, status: nil),
        Event(name: "PermissionRequest", timeout: 1800, status: holding),
        Event(name: "Notification", timeout: 5, status: nil),
        Event(name: "Stop", timeout: 1800, status: holding),
        Event(name: "SessionEnd", timeout: 5, status: nil),
    ]

    static let codexEvents: [Event] = [
        Event(name: "SessionStart", timeout: 5, status: nil),
        Event(name: "PermissionRequest", timeout: 1800, status: holding),
        Event(name: "Stop", timeout: 1800, status: holding),
        Event(name: "SessionEnd", timeout: 3, status: nil),
    ]

    public static func claudeSettings(home: URL) -> URL { home.appendingPathComponent(".claude/settings.json") }

    public static func codexHome(home: URL) -> URL {
        if let h = ProcessInfo.processInfo.environment["CODEX_HOME"], !h.isEmpty { return URL(fileURLWithPath: h) }
        return home.appendingPathComponent(".codex")
    }

    public static func quoted(_ path: String) -> String {
        path.contains(" ") ? "\"\(path)\"" : path
    }

    // MARK: Hooks JSON (Claude Code settings.json and Codex hooks.json share the shape)

    public static func hooksPlan(file: URL, kairo: String, agent: AgentKind, remove: Bool) throws -> InstallPlan {
        let before = try? String(contentsOf: file, encoding: .utf8)
        var root: [String: Any] = [:]
        if let before, !before.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let obj = KairoJSON.object(Data(before.utf8)) else {
                throw SocketError.io("\(file.path) isn't valid JSON. Fix it first; Kairo won't overwrite it.")
            }
            root = obj
        }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        // Remove every earlier Kairo entry, from any event.
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept: [[String: Any]] = groups.compactMap { g in
                var g = g
                let handlers = (g["hooks"] as? [[String: Any]] ?? []).filter { !(($0["command"] as? String) ?? "").contains(marker) }
                if handlers.isEmpty { return nil }
                g["hooks"] = handlers
                return g
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        if !remove {
            let command = "\(quoted(kairo)) hook --agent \(agent.rawValue)"
            for e in agent == .codex ? codexEvents : claudeEvents {
                var h: [String: Any] = ["type": "command", "command": command]
                if let t = e.timeout { h["timeout"] = t }
                if let s = e.status { h["statusMessage"] = s }
                var groups = hooks[e.name] as? [[String: Any]] ?? []
                groups.append(["hooks": [h]])
                hooks[e.name] = groups
            }
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        var after = String(decoding: data, as: UTF8.self)
        after = after.replacingOccurrences(of: "\" : ", with: "\": ") + "\n"
        if let before, KairoJSON.object(Data(before.utf8)).map({ NSDictionary(dictionary: $0) == NSDictionary(dictionary: root) }) == true {
            after = before
        }
        return InstallPlan(file: file, before: before, after: after)
    }

    // MARK: Codex MCP entry (config.toml)

    static let tomlStart = "# >>> kairo >>>"
    static let tomlEnd = "# <<< kairo <<<"

    public static func codexMCPPlan(home: URL, kairo: String, remove: Bool) -> InstallPlan {
        let file = codexHome(home: home).appendingPathComponent("config.toml")
        let before = try? String(contentsOf: file, encoding: .utf8)
        var text = before ?? ""
        if let s = text.range(of: tomlStart), let e = text.range(of: tomlEnd, range: s.upperBound..<text.endIndex) {
            var end = e.upperBound
            if end < text.endIndex, text[end] == "\n" { end = text.index(after: end) }
            text.removeSubrange(s.lowerBound..<end)
        }
        let alreadyHasServer = text.contains("[mcp_servers.kairo]")
        if !remove && !alreadyHasServer {
            if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
            if !text.isEmpty && !text.hasSuffix("\n\n") { text += "\n" }
            let esc = kairo.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            text += """
            \(tomlStart)
            [mcp_servers.kairo]
            command = "\(esc)"
            args = ["mcp"]
            \(tomlEnd)

            """
        }
        return InstallPlan(file: file, before: before, after: text)
    }

    public static func plans(for agent: AgentKind, home: URL, kairo: String, remove: Bool) throws -> [InstallPlan] {
        switch agent {
        case .claudeCode:
            return [try hooksPlan(file: claudeSettings(home: home), kairo: kairo, agent: .claudeCode, remove: remove)]
        case .codex:
            return [try hooksPlan(file: codexHome(home: home).appendingPathComponent("hooks.json"), kairo: kairo, agent: .codex, remove: remove),
                    codexMCPPlan(home: home, kairo: kairo, remove: remove)]
        default:
            return []
        }
    }

    /// Writes a plan, keeping a one-time backup of the original file next to it.
    public static func apply(_ plan: InstallPlan) throws {
        guard plan.changed else { return }
        let fm = FileManager.default
        try fm.createDirectory(at: plan.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let before = plan.before {
            let backup = plan.file.appendingPathExtension("kairo-backup")
            if !fm.fileExists(atPath: backup.path) { try before.write(to: backup, atomically: true, encoding: .utf8) }
        }
        try plan.after.write(to: plan.file, atomically: true, encoding: .utf8)
    }

    public static func isInstalled(_ agent: AgentKind, home: URL) -> Bool {
        let file: URL
        switch agent {
        case .claudeCode: file = claudeSettings(home: home)
        case .codex: file = codexHome(home: home).appendingPathComponent("hooks.json")
        default: return false
        }
        return ((try? String(contentsOf: file, encoding: .utf8)) ?? "").contains(marker)
    }

    /// The one-liner that adds Kairo's MCP server to Claude Code for every project.
    public static func claudeMCPCommand(kairo: String) -> String {
        "claude mcp add --scope user kairo -- \(quoted(kairo)) mcp"
    }

    /// zsh/bash hooks that report finished commits and test runs as breakpoints.
    public static func shellInit(kairo: String, shell: String) -> String {
        let k = quoted(kairo)
        // Shell `case` patterns: a cheap filter so ordinary commands never spawn a process.
        let filter = #"*commit*|git\ ci\ *|gc|gc\ *|gcmsg*|gcam*|gca*|*test*|*rspec*|*jest*|cargo\ t|cargo\ t\ *"#
        if shell.contains("bash") {
            return """
            # Kairo: tell Kairo when a commit or test run finishes, so it can brief you then.
            __kairo_preexec() { [[ "$BASH_COMMAND" == __kairo_precmd* ]] || __kairo_cmd="$BASH_COMMAND"; }
            __kairo_precmd() {
              local s=$?
              case "$__kairo_cmd" in \(filter)) (\(k) mark --status "$s" --after "$__kairo_cmd" >/dev/null 2>&1 &) ;; esac
              __kairo_cmd=""
            }
            trap '__kairo_preexec' DEBUG
            PROMPT_COMMAND="__kairo_precmd${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
            """
        }
        return """
        # Kairo: tell Kairo when a commit or test run finishes, so it can brief you then.
        autoload -Uz add-zsh-hook
        __kairo_preexec() { __kairo_cmd="$1"; }
        __kairo_precmd() {
          local s=$?
          case "$__kairo_cmd" in \(filter)) (\(k) mark --status "$s" --after "$__kairo_cmd" >/dev/null 2>&1 &) ;; esac
          __kairo_cmd=""
        }
        add-zsh-hook preexec __kairo_preexec
        add-zsh-hook precmd __kairo_precmd
        """
    }
}
