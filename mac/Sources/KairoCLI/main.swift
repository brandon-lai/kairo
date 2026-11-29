import Foundation
import KairoCore

setvbuf(stdout, nil, _IOLBF, 0)

// MARK: - Arguments

struct Args {
    var positional: [String] = []
    var values: [String: String] = [:]
    var switches: Set<String> = []

    static let switchNames: Set<String> = ["json", "dry-run", "day", "fast", "blocked", "not-blocked", "destructive", "help", "on-device"]

    init(_ argv: [String]) {
        var i = 0
        while i < argv.count {
            let a = argv[i]
            if a == "--" { positional += argv[(i + 1)...]; break }
            if a.hasPrefix("--") {
                let body = String(a.dropFirst(2))
                if let eq = body.firstIndex(of: "=") {
                    values[String(body[..<eq])] = String(body[body.index(after: eq)...])
                } else if Self.switchNames.contains(body) {
                    switches.insert(body)
                } else if i + 1 < argv.count {
                    values[body] = argv[i + 1]
                    i += 1
                } else {
                    switches.insert(body)
                }
            } else if a == "-h" {
                switches.insert("help")
            } else {
                positional.append(a)
            }
            i += 1
        }
    }

    subscript(_ key: String) -> String? { values[key] }
    func has(_ key: String) -> Bool { switches.contains(key) }
}

let argv = Array(CommandLine.arguments.dropFirst())
let command = argv.first ?? "help"
let args = Args(Array(argv.dropFirst()))

func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data(("kairo: " + message + "\n").utf8))
    exit(code)
}

let notRunning = "Kairo isn't running. Open Kairo.app, or run `kairo serve` in another terminal."

@discardableResult
func request(_ req: [String: Any], timeout: TimeInterval = 10) -> [String: Any] {
    do {
        let r = try SocketClient.request(req, timeout: timeout)
        if r["ok"] as? Bool == false { fail(r["error"] as? String ?? "Kairo refused that.") }
        return r
    } catch SocketError.notRunning {
        fail(notRunning, code: 2)
    } catch {
        fail("\(error)")
    }
}

func printJSON(_ obj: Any) {
    guard JSONSerialization.isValidJSONObject(obj),
          let d = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    else { return print("{}") }
    print(String(decoding: d, as: UTF8.self))
}

/// The absolute path of this binary, for hook commands and the shell snippet.
var selfPath: String {
    if let p = Bundle.main.executableURL?.resolvingSymlinksInPath().path { return p }
    return URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.path
}

func date(_ any: Any?) -> Date? {
    (any as? String).flatMap { KairoJSON.iso.date(from: $0) ?? KairoJSON.isoPlain.date(from: $0) }
}

func ago(_ d: Date?) -> String {
    guard let d else { return "" }
    let t = Date().timeIntervalSince(d)
    return t < 45 ? "now" : Format.duration(t)
}

func pad(_ s: String, _ n: Int) -> String {
    s.count >= n ? String(s.prefix(n - 1)) + " " : s.padding(toLength: n, withPad: " ", startingAt: 0)
}

func agentRef() -> [String: Any] {
    let name = args["agent"] ?? ProcessInfo.processInfo.environment["KAIRO_AGENT"] ?? "Shell"
    let kind = args["kind"] ?? AgentKind.other.rawValue
    guard AgentKind(rawValue: kind) != nil else {
        fail("--kind is one of \(AgentKind.allCases.map(\.rawValue).joined(separator: ", ")).")
    }
    return ["id": args["id"] ?? "cli:" + name.lowercased().replacingOccurrences(of: " ", with: "-"), "name": name, "kind": kind]
}

func deadline() -> String? {
    guard let raw = args["deadline"] else { return nil }
    guard let d = Wire.parseDeadline(raw) else { fail("--deadline takes 10m, 2h, 5pm, 17:30 or an ISO date.") }
    return KairoJSON.iso.string(from: d)
}

let attentionLabels: [String: String] = [
    "deep_focus": "deep focus", "light_work": "light work", "between_tasks": "between tasks",
    "in_meeting": "in a meeting", "away": "away",
]

// MARK: - Commands

func status() {
    let s = request(["type": "status"])
    if args.has("json") { return printJSON(s) }
    let p = s["presentation"] as? [String: Any] ?? [:]
    var head = "Kairo · \(s["mode"] as? String ?? "?")"
    if s["paused"] as? Bool == true { head += " · paused" }
    head += " · " + (attentionLabels[s["attention"] as? String ?? ""] ?? "attention unknown")
    head += " · notch: \(p["mode"] as? String ?? "?")"
    if let held = p["held"] as? Int, held > 0 { head += ", \(held) held" }
    print(head)

    let agents = (s["agents"] as? [[String: Any]] ?? []).filter { $0["ended"] as? Bool != true }
    if !agents.isEmpty {
        print("\nAgents")
        for a in agents {
            let name = (a["agent"] as? [String: Any])?["name"] as? String ?? "Agent"
            let state = (a["state"] as? String).flatMap(ThreadState.init)?.label ?? ""
            print("  \(pad(name, 16))\(pad(state, 11))\(pad(ago(date(a["since"])), 8))\(a["line"] as? String ?? "")")
        }
    }
    let open = s["open"] as? [[String: Any]] ?? []
    if !open.isEmpty {
        print("\nWaiting on you")
        for t in open {
            let name = (t["agent"] as? [String: Any])?["name"] as? String ?? "Agent"
            let q = (t["ask"] as? [String: Any])?["question"] as? String ?? t["title"] as? String ?? ""
            let route = (t["route"] as? String ?? "").replacingOccurrences(of: "_", with: " ")
            print("  \(pad(t["id"] as? String ?? "", 14))\(pad(name, 16))\(pad(ago(date(t["needs_you_since"] ?? t["created_at"])), 8))\(pad(route, 10))\(q)")
        }
        print("\n  kairo approve|deny|answer <id> [text]")
    }
    if let b = s["briefing"] as? [String: Any] {
        print("\nBriefing open (\(b["why"] as? String ?? "")):\n  \(b["headline"] as? String ?? "")")
    }
    if agents.isEmpty && open.isEmpty { print("\nNothing waiting. Agents appear here once they report or hit a hook.") }
}

func report() {
    guard let title = args["title"] ?? args.positional.first else {
        fail("usage: kairo report --agent NAME --status working|needs_you|done|failed --title TEXT")
    }
    let st = args["status"] ?? "working"
    guard ThreadState(rawValue: st) != nil else { fail("--status is working, needs_you, done or failed.") }
    var r: [String: Any] = ["agent": agentRef(), "status": st, "title": title,
                            "cwd": args["cwd"] ?? FileManager.default.currentDirectoryPath]
    for k in ["topic", "detail", "thread"] { if let v = args[k] { r[k] = v } }
    if let d = deadline() { r["deadline"] = d }
    let out = request(["type": "report_status", "report": r])
    if args.has("json") { return printJSON(out) }
    print(out["thread"] as? String ?? "")
    for m in out["messages"] as? [[String: Any]] ?? [] { print("Message from you: \(m["text"] as? String ?? "")") }
}

func ask() {
    guard let question = args.positional.first ?? args["question"] else {
        fail("usage: kairo ask \"QUESTION\" [--guess G] [--blocked|--not-blocked] [--options A,B] [--deadline 5pm] [--wait SECONDS]")
    }
    var a: [String: Any] = ["agent": agentRef(), "question": question,
                            "cwd": args["cwd"] ?? FileManager.default.currentDirectoryPath]
    if let g = args["guess"] { a["best_guess"] = g }
    if args.has("blocked") { a["blocked"] = true }
    if args.has("not-blocked") { a["blocked"] = false }
    if args.has("destructive") { a["destructive"] = true }
    if let o = args["options"] { a["options"] = o.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
    if let t = args["type"] { a["question_type"] = t }
    if let t = args["topic"] { a["topic"] = t }
    if let t = args["thread"] { a["thread"] = t }
    if let d = deadline() { a["deadline"] = d }
    let wait = Double(args["wait"] ?? "0") ?? 0
    if wait > 0 { a["wait_seconds"] = wait }
    let out = request(["type": "ask", "ask": a], timeout: wait + 15)
    if args.has("json") { return printJSON(out) }
    switch out["reply"] as? String {
    case "answer":
        print(out["answer"] as? String ?? "")
    case "proceed_on_guess":
        print("proceed_on_guess")
    default:
        print("wait")
        FileHandle.standardError.write(Data("Kairo is holding it as \(out["thread"] as? String ?? "?"). Poll with --thread, or pass --wait.\n".utf8))
        exit(75)
    }
}

/// Runs as a Claude Code or Codex hook. Fails open: if Kairo is down or slow, the agent behaves as if Kairo weren't installed.
func hook() -> Never {
    let source = AgentKind(rawValue: args["agent"] ?? "claude-code") ?? .claudeCode
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let payload = KairoJSON.object(input) ?? [:]
    let event = payload["hook_event_name"] as? String ?? ""
    let holds = event == "PermissionRequest" || event == "Stop"
    let timeout: TimeInterval = holds ? 1790 : (source == .codex && event == "SessionEnd" ? 2.5 : 4)
    var stdout = Wire.hookStdout(.passthrough, event: event, source: source)
    if !input.isEmpty,
       let r = try? SocketClient.request(["type": "hook", "source": source.rawValue,
                                          "payload_text": String(decoding: input, as: UTF8.self)], timeout: timeout),
       let s = r["stdout"] as? String {
        stdout = s
    }
    if !stdout.isEmpty { FileHandle.standardOutput.write(Data((stdout + "\n").utf8)) }
    exit(0)
}

func mark() {
    guard let after = args["after"] else { fail("usage: kairo mark --status N --after COMMAND") }
    let out = request(["type": "mark", "after": after, "status": Int(args["status"] ?? "1") ?? 1,
                       "cwd": FileManager.default.currentDirectoryPath], timeout: 3)
    if let b = out["breakpoint"] as? String { print(b) }
}

func breakpoint() {
    let name = args.positional.first ?? "manual"
    guard Breakpoint(rawValue: name) != nil else {
        fail("breakpoint is one of commit, tests_passed, app_switch, input_pause, meeting_ended, returned, manual.")
    }
    let out = request(["type": "breakpoint", "name": name])
    if let b = out["briefing"] as? [String: Any] { print(b["headline"] as? String ?? "") } else { print("Nothing to brief.") }
}

func attention() {
    let state = args.positional.first ?? "auto"
    guard state == "auto" || AttentionState(rawValue: state) != nil else {
        fail("attention is auto, deep_focus, light_work, between_tasks, in_meeting or away.")
    }
    var req: [String: Any] = ["type": "attention", "state": state]
    var ctx: [String: Any] = [:]
    for (flag, key) in [("app", "app_name"), ("window", "window_title"), ("repo", "repo"), ("task", "task")] {
        if let v = args[flag] { ctx[key] = v }
    }
    if !ctx.isEmpty { req["context"] = ctx }
    let out = request(req)
    print(attentionLabels[out["attention"] as? String ?? ""] ?? "unknown")
}

func action(_ name: String, needsThread: Bool) {
    var req: [String: Any] = ["type": "action", "action": name]
    var rest = args.positional
    if needsThread {
        guard !rest.isEmpty else { fail("usage: kairo \(command) <thread> [text]  (ids are in `kairo status`)") }
        req["thread"] = rest.removeFirst()
    }
    if !rest.isEmpty { req["text"] = rest.joined(separator: " ") }
    for k in ["agent", "question_type"] { if let v = args[k] { req[k] = v } }
    let out = request(req)
    if let note = out["note"] as? String { print(note) } else { print("Done.") }
}

func rules() {
    let op = args.positional.first ?? "list"
    switch op {
    case "list":
        let out = request(["type": "rules"])
        let list = out["rules"] as? [[String: Any]] ?? []
        if args.has("json") { return printJSON(list) }
        if list.isEmpty { return print("No rules yet. Add one: kairo rules add approve --category tests --repo api") }
        for r in list {
            guard let rule = Wire.decode(Rule.self, r) else { continue }
            print("  \(pad(rule.id, 10))\(rule.sentence)\(rule.enabled ? "" : " (off)")  ·  used \(rule.hits)×")
        }
    case "add":
        guard args.positional.count > 1, let action = RuleAction(rawValue: args.positional[1]) else {
            fail("usage: kairo rules add approve|deny|answer|proceed|hold|brief [--category tests|build|lint|read_only] [--pattern GLOB] [--tool NAME] [--repo NAME] [--agent NAME] [--answer TEXT]")
        }
        var r: [String: Any] = ["action": action.rawValue]
        if let c = args["category"] {
            guard CommandCategory(rawValue: c) != nil else { fail("--category is tests, build, lint or read_only.") }
            r["category"] = c
        }
        for k in ["pattern", "tool", "repo", "agent", "answer"] { if let v = args[k] { r[k] = v } }
        if action == .answer, r["answer"] == nil { fail("An answer rule needs --answer TEXT.") }
        let out = request(["type": "rules", "op": "add", "rule": r])
        if let rule = Wire.decode(Rule.self, out["rule"]) { print("\(rule.id)  \(rule.sentence)") }
    case "remove", "rm":
        guard args.positional.count > 1 else { fail("usage: kairo rules remove <id>") }
        request(["type": "rules", "op": "remove", "id": args.positional[1]])
        print("Removed.")
    default:
        fail("rules is list, add or remove.")
    }
}

func log() {
    let out = request(["type": "log", "limit": Int(args["limit"] ?? "30") ?? 30])
    let entries = out["log"] as? [[String: Any]] ?? []
    if args.has("json") { return printJSON(entries) }
    let f = DateFormatter()
    f.dateFormat = "MMM d HH:mm:ss"
    for e in entries {
        let at = date(e["at"]).map(f.string) ?? ""
        let shadow = e["shadow"] as? Bool == true ? " [shadow]" : ""
        print("\(at)  \(pad(e["kind"] as? String ?? "", 12))\(e["text"] as? String ?? "")\(shadow)")
    }
}

func metrics() {
    let out = request(["type": "metrics"], timeout: 20)
    let rows = (out["metrics"] as? [[String: Any]] ?? []).compactMap { Wire.decode(MetricRow.self, $0) }
    if args.has("json") { return printJSON(out["metrics"] ?? []) }
    for m in rows {
        print("\(m.name)\n  \(m.value)\(m.baseline.map { "  (before Kairo: \($0))" } ?? "")\n  \(m.question)\n")
    }
}

func install(remove: Bool) {
    let which = args.positional.first ?? "all"
    let agents: [AgentKind]
    switch which {
    case "all": agents = [.claudeCode, .codex]
    case "claude-code", "claude": agents = [.claudeCode]
    case "codex": agents = [.codex]
    default: fail("install takes claude-code, codex or all.")
    }
    let home = FileManager.default.homeDirectoryForCurrentUser
    for agent in agents {
        let plans: [InstallPlan]
        do { plans = try Installer.plans(for: agent, home: home, kairo: selfPath, remove: remove) } catch { fail("\(error)") }
        for plan in plans {
            let name = plan.file.path.replacingOccurrences(of: home.path, with: "~")
            if !plan.changed { print("\(name): already \(remove ? "clean" : "set up")"); continue }
            if args.has("dry-run") {
                print("--- \(name) would become:\n\(plan.after)")
                continue
            }
            do { try Installer.apply(plan) } catch { fail("Couldn't write \(name): \(error)") }
            print("\(name): \(remove ? "removed Kairo" : "added Kairo")\(plan.before == nil ? "" : " (backup at \(name).kairo-backup)")")
        }
    }
    guard !remove, !args.has("dry-run") else { return }
    if agents.contains(.claudeCode) {
        print("\nClaude Code: hooks are live in new sessions. To let agents ask Kairo directly, also run:\n  \(Installer.claudeMCPCommand(kairo: selfPath))")
    }
    if agents.contains(.codex) {
        print("\nCodex: open Codex and run /hooks once to trust Kairo's hooks. The MCP server is in config.toml.")
    }
    print("\nKairo starts in shadow mode: it watches and logs what it would have done. Switch with `kairo mode live`.")
}

func serve() -> Never {
    if (try? SocketClient.request(["type": "ping"], timeout: 1)) != nil {
        fail("Kairo is already running (the app, or another `kairo serve`).")
    }
    do { try KairoPaths.ensureHome() } catch { fail("Can't create \(KairoPaths.home.path): \(error)") }
    let store: Store
    do { store = try Store(url: KairoPaths.database) } catch { fail("Can't open the database: \(error)") }
    let desk = KairoService.load(store: store)
    let service = KairoService(desk: desk, store: store)
    let drafter: (Desk) -> Drafter? = { d in
        if let key = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"], !key.isEmpty {
            return AnthropicDrafter(key: key, rules: { [weak d] in d?.rules ?? [] })
        }
        return OnDevice.makeDrafter(rules: { [weak d] in d?.rules ?? [] })
    }
    service.makeDrafter = drafter
    desk.drafter = drafter(desk)
    do { try service.start() } catch { fail("Can't listen on \(KairoPaths.socket): \(error)") }
    service.startTicking()
    var sources: [DispatchSourceSignal] = []
    for sig in [SIGINT, SIGTERM] {
        signal(sig, SIG_IGN)
        let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        s.setEventHandler { service.stop(); exit(0) }
        s.resume()
        sources.append(s)
    }
    let d = desk.drafter.map { $0 is AnthropicDrafter ? "Claude" : "on-device model" } ?? "none"
    print("Kairo is listening on \(KairoPaths.socket)")
    print("Mode: \(desk.settings.mode.rawValue) · drafts: \(d) · attention: set it with `kairo attention`, there's no screen here.")
    withExtendedLifetime(sources) { dispatchMain() }
}

func draft() {
    guard let question = args.positional.first else { fail("usage: kairo draft \"QUESTION\" [--guess G] [--on-device]") }
    let key = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? ""
    let drafter: Drafter
    if !key.isEmpty, !args.has("on-device") {
        drafter = AnthropicDrafter(key: key)
    } else if let d = OnDevice.makeDrafter(rules: { [] }) {
        drafter = d
    } else {
        fail("No drafter: set ANTHROPIC_API_KEY, or use macOS 26 with Apple Intelligence on.")
    }
    var ctx = WorkContext()
    ctx.task = args["task"]
    ctx.windowTitle = args["window"]
    ctx.repo = args["repo"]
    let ask = Ask(kind: .question, question: question, bestGuess: args["guess"], blocked: true)
    var result: Draft??
    let started = Date()
    drafter.draft(ask: ask, agent: AgentRef(id: "cli", name: args["agent"] ?? "Agent"), cwd: FileManager.default.currentDirectoryPath,
                  context: ctx, history: [], completion: { result = .some($0) })
    while result == nil, Date().timeIntervalSince(started) < 60 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    guard let r = result, let d = r else { fail("The drafter returned nothing.") }
    print(d.text)
    print(String(format: "confidence %.2f · %@ · %.1fs", d.confidence, d.rationale, Date().timeIntervalSince(started)))
}

func demo() {
    guard let ping = try? SocketClient.request(["type": "ping"], timeout: 2) else { fail(notRunning, code: 2) }
    if ping["demo"] as? Bool == true { _ = try? SocketClient.request(["type": "demo", "op": "end"], timeout: 2) }
    let interactive = !args.has("fast")
    signal(SIGINT, SIG_IGN)
    let stop = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
    stop.setEventHandler {
        _ = try? SocketClient.request(["type": "demo", "op": "end"], timeout: 2)
        print("\nDemo stopped. Your real queue is back.")
        exit(130)
    }
    stop.resume()
    let runner = ScenarioRunner(interactive: interactive, out: { print($0) }) { req, wait, then in
        if wait { return try SocketClient.request(req, timeout: 60) }
        DispatchQueue.global().async {
            if let r = try? SocketClient.request(req, timeout: 1800) { then?(r) }
        }
        return nil
    }
    do {
        try withExtendedLifetime(stop) { try runner.run(args.has("day") ? Scenario.day() : Scenario.demo()) }
    } catch {
        _ = try? SocketClient.request(["type": "demo", "op": "end"], timeout: 2)
        fail("Demo stopped: \(error)")
    }
}

let help = """
Kairo: the chief of staff for every agent you run.

  kairo status                      What every agent is doing and what waits on you
  kairo install [claude-code|codex|all] [--dry-run]
  kairo uninstall [claude-code|codex|all]
  kairo shell-init [zsh|bash]       Print the shell hook that marks commits and test runs as breaks
  kairo demo [--day] [--fast]       Play the 90-second demo (or a whole day) on a throwaway desk

Answering
  kairo approve|deny <id> [reason]
  kairo answer <id> TEXT            Also: confirm, correct <id> TEXT, later, terminal, dismiss, undo
  kairo brief                       Take your break now: open the briefing
  kairo close                       Close the briefing (unfinished items go back in the queue)
  kairo feedback good_timing|too_early|should_have_told_me [<id>]

For agents and scripts
  kairo report --agent NAME [--kind K] --status working|needs_you|done|failed --title TEXT [--topic T]
  kairo ask "QUESTION" [--agent NAME] [--guess G] [--blocked|--not-blocked] [--options A,B]
            [--deadline 5pm|10m] [--wait SECONDS] [--json]
            Prints the answer, proceed_on_guess, or wait (exit 75)
  kairo hook --agent claude-code|codex   (used by the installed hooks)
  kairo mcp                         Stdio MCP server with report_status and ask
  kairo mark --status N --after CMD (used by shell-init)

Settings
  kairo mode shadow|live            Shadow only watches and logs what it would have done
  kairo pause [MINUTES] / kairo resume
  kairo attention deep_focus|light_work|between_tasks|in_meeting|away|auto
  kairo breakpoint [NAME]
  kairo rules [list] | add ACTION [--category tests] [--repo NAME] ... | remove ID
  kairo promote --agent claude-code --question_type TYPE
  kairo log [--limit N] / kairo metrics
  kairo draft "QUESTION" [--guess G] [--on-device]   Try the drafter without a running Kairo
  kairo serve                       Run Kairo headless (no notch) on this socket

Socket: \(KairoPaths.socket)
"""

if args.has("help") && command != "hook" {
    print(help)
    exit(0)
}

switch command {
case "help", "-h", "--help": print(help)
case "version", "--version": print("kairo \(Wire.version)")
case "status": status()
case "report": report()
case "ask": ask()
case "hook": hook()
case "mcp": MCPServer().run()
case "mark": mark()
case "breakpoint": breakpoint()
case "attention": attention()
case "brief": breakpoint()
case "close": action("close_briefing", needsThread: false)
case "approve", "deny", "answer", "confirm", "correct", "later", "terminal", "dismiss", "undo":
    action(command, needsThread: true)
case "feedback":
    guard let f = args.positional.first, Feedback(rawValue: f) != nil else { fail("feedback is good_timing, too_early or should_have_told_me.") }
    var req: [String: Any] = ["type": "action", "action": "feedback", "text": f]
    if args.positional.count > 1 { req["thread"] = args.positional[1] }
    print(request(req)["note"] as? String ?? "Noted.")
case "mode": action("mode", needsThread: false)
case "pause": action("pause", needsThread: false)
case "resume": action("resume", needsThread: false)
case "promote": action("promote", needsThread: false)
case "rules": rules()
case "log": log()
case "metrics": metrics()
case "install": install(remove: false)
case "uninstall": install(remove: true)
case "shell-init":
    let shell = args.positional.first ?? ProcessInfo.processInfo.environment["SHELL"] ?? "zsh"
    print(Installer.shellInit(kairo: selfPath, shell: shell))
case "serve": serve()
case "draft": draft()
case "demo": demo()
case "ping":
    let p = request(["type": "ping"], timeout: 2)
    print("Kairo \(p["version"] as? String ?? "") · \(p["mode"] as? String ?? "") · pid \(p["pid"] as? Int ?? 0)\(p["demo"] as? Bool == true ? " · demo running" : "")")
default:
    fail("Unknown command “\(command)”. Try `kairo help`.")
}
