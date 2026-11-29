import Foundation

/// Glue between the socket, the Desk and the Store. The app and `kairo serve`
/// both run one of these; every request is handled on `queue`.
public final class KairoService {
    /// The active desk. During `kairo demo` this is a throwaway in-memory desk.
    public private(set) var desk: Desk
    public let store: Store?
    private var realDesk: Desk?
    private let demoClock = DemoClock()
    public var isDemo: Bool { realDesk != nil }
    /// Fires on any change to the active desk, including a swap.
    public var onChange: (() -> Void)?
    /// The demo asks the app to show something: "open_loops", "briefing", "settings".
    public var onUI: ((String) -> Void)?
    public var makeDrafter: ((Desk) -> Drafter?)?
    public private(set) var server: SocketServer?
    /// The app's attention engine hears about breakpoints so the between-tasks window opens.
    public var onBreakpoint: ((Breakpoint) -> Void)?
    /// The app overrides attention through its engine; headless mode sets the Desk directly.
    public var onAttentionOverride: ((AttentionState?) -> Void)?
    public var onShowBriefing: (() -> Void)?

    public init(desk: Desk, store: Store?) {
        self.desk = desk
        self.store = store
        desk.onThread = { [weak store] t in store?.save(t) }
        desk.onLog = { [weak store] e in store?.append(e) }
        desk.onConfig = { [weak self] in self?.persistConfig() }
        desk.onChange = { [weak self] in self?.onChange?() }
    }

    /// A Desk restored from the store: settings, rules, ladder, cards and the last two days of threads.
    public static func load(store: Store?, clock: @escaping () -> Date = Date.init) -> Desk {
        let settings = store?.get("settings", as: KairoSettings.self) ?? KairoSettings()
        let rules = store?.get("rules", as: [Rule].self) ?? []
        let ladder = store?.get("ladder", as: Ladder.self) ?? Ladder()
        let desk = Desk(settings: settings, rules: rules, ladder: ladder, clock: clock)
        let threads = store?.threads(since: clock().addingTimeInterval(-2 * 86_400)) ?? []
        desk.restore(threads: threads, cards: store?.get("cards", as: [CircleBackCard].self) ?? [])
        return desk
    }

    public func persistConfig() {
        guard let store else { return }
        store.put("settings", desk.settings)
        store.put("rules", desk.rules)
        store.put("ladder", desk.ladder)
        store.put("cards", desk.cards)
    }

    public func start(path: String = KairoPaths.socket, queue: DispatchQueue = .main) throws {
        let s = SocketServer(path: path, queue: queue) { [weak self] req, conn in
            self?.handle(req, send: { conn.send($0) }, onClose: { conn.onClose.append($0) })
        }
        try s.start()
        server = s
    }

    public func stop() {
        server?.stop()
        server = nil
        ticker?.cancel()
        ticker = nil
    }

    private var ticker: DispatchSourceTimer?

    /// Deadlines, max hold and expiring hook waits are checked on a timer, not only when something arrives.
    public func startTicking(every seconds: TimeInterval = 5, queue: DispatchQueue = .main) {
        ticker?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + seconds, repeating: seconds, leeway: .milliseconds(500))
        t.setEventHandler { [weak self] in self?.desk.tick() }
        t.resume()
        ticker = t
    }

    // MARK: - Dispatch

    public func handle(_ req: [String: Any], send: @escaping ([String: Any]) -> Void,
                       onClose: (@escaping () -> Void) -> Void) {
        let type = req["type"] as? String ?? ""
        switch type {
        case "ping":
            send(["ok": true, "version": Wire.version, "mode": desk.settings.mode.rawValue, "pid": Int(getpid()), "demo": isDemo])

        case "report_status":
            guard var r = Wire.decode(StatusReport.self, req["report"] ?? req) else {
                return send(error("report_status needs agent, status and title."))
            }
            if r.agent.kind == .other, let k = (req["agent_kind"] as? String).flatMap(AgentKind.init) { r.agent.kind = k }
            let (thread, messages) = desk.report(r)
            send(["ok": true, "thread": thread, "messages": Wire.messages(messages)])

        case "ask":
            guard let a = Wire.decode(AskRequest.self, req["ask"] ?? req), !a.question.isEmpty || a.thread != nil else {
                return send(error("ask needs agent and question (or thread to poll)."))
            }
            var id: String?
            var early: AgentReply?
            let agentId = a.agent.id
            let tid = desk.ask(a) { [weak self] reply in
                guard let id else { early = reply; return }
                send(self?.askPayload(reply, thread: id, agent: agentId) ?? Wire.askReply(reply, thread: id))
            }
            id = tid
            if let early { send(askPayload(early, thread: tid, agent: agentId)) }

        case "hook":
            let source = (req["source"] as? String).flatMap(AgentKind.init) ?? .claudeCode
            var payload = req["payload"] as? [String: Any]
            if payload == nil, let text = req["payload_text"] as? String { payload = KairoJSON.object(Data(text.utf8)) }
            guard let payload else { return send(error("hook needs the hook's JSON payload.")) }
            let event = payload["hook_event_name"] as? String ?? ""
            var answered = false
            let tid = desk.hook(source: source, payload: payload) { reply in
                answered = true
                send(["ok": true, "stdout": Wire.hookStdout(reply, event: event, source: source)])
            }
            if !answered, let tid {
                onClose { [weak self] in self?.desk.peerClosed(thread: tid) }
            }

        case "mark":
            let command = req["after"] as? String ?? ""
            let status = (req["status"] as? Int) ?? Int(req["status"] as? String ?? "") ?? 1
            desk.noteCommand(command, cwd: req["cwd"] as? String)
            if let b = Wire.breakpoint(after: command, status: status) {
                breakpoint(b)
                send(["ok": true, "breakpoint": b.rawValue])
            } else {
                send(["ok": true])
            }

        case "breakpoint":
            let b = (req["name"] as? String).flatMap(Breakpoint.init) ?? .manual
            breakpoint(b)
            send(["ok": true, "breakpoint": b.rawValue, "briefing": desk.briefing.map(Wire.encode) ?? NSNull()])

        case "attention":
            let raw = req["state"] as? String ?? "auto"
            let state = AttentionState(rawValue: raw)
            if let onAttentionOverride, !isDemo {
                onAttentionOverride(state)
            } else if let state {
                var ctx = desk.context
                if let c = Wire.decode(WorkContext.self, req["context"]) { ctx = c }
                desk.setAttention(state, context: ctx)
            }
            send(["ok": true, "attention": desk.attention.rawValue])

        case "context":
            if let c = Wire.decode(WorkContext.self, req["context"] ?? req) { desk.setAttention(desk.attention, context: c) }
            send(["ok": true])

        case "status":
            send(status())

        case "demo":
            send(demo(req))

        case "action":
            send(action(req))

        case "rules":
            send(rules(req))

        case "log":
            let limit = req["limit"] as? Int ?? 40
            let entries = store?.log(limit: limit) ?? Array(desk.recentLog.suffix(limit))
            send(["ok": true, "log": entries.map(Wire.encode)])

        case "metrics":
            send(["ok": true, "metrics": metrics().map(Wire.encode)])

        case "settings":
            if let patch = req["patch"] as? [String: Any] {
                var current = (Wire.encode(desk.settings) as? [String: Any]) ?? [:]
                for (k, v) in patch { current[k] = v }
                guard let s = Wire.decode(KairoSettings.self, current) else { return send(error("Unreadable settings.")) }
                desk.settings = s
            }
            send(["ok": true, "settings": Wire.encode(desk.settings)])

        default:
            send(error("Unknown request type “\(type)”."))
        }
    }

    // MARK: - Demo

    private final class DemoClock { var offset: TimeInterval = 0 }

    private func demo(_ req: [String: Any]) -> [String: Any] {
        switch req["op"] as? String ?? "" {
        case "begin":
            if realDesk == nil { realDesk = desk }
            demoClock.offset = 0
            let clock = demoClock
            var s = KairoSettings()
            s.mode = .live
            s.answersEnabled = true
            let d = Desk(settings: s, clock: { Date().addingTimeInterval(clock.offset) })
            if let seed = req["ladder"] as? [[String: Any]] {
                for e in seed {
                    if let a = e["agent"] as? String, let t = e["question_type"] as? String {
                        d.setLevel(agent: a, type: t, level: .autonomous)
                    }
                }
            }
            d.drafter = (req["drafter"] as? String ?? "scripted") == "scripted" ? ScriptedDrafter() : makeDrafter?(d)
            d.onChange = { [weak self] in self?.onChange?() }
            desk = d
            onChange?()
            return ["ok": true, "drafter": d.drafter.map { String(describing: type(of: $0)) } ?? NSNull()]
        case "set_clock":
            guard let at = (req["at"] as? String).flatMap({ KairoJSON.iso.date(from: $0) ?? KairoJSON.isoPlain.date(from: $0) }) else {
                return error("set_clock needs at (ISO 8601).")
            }
            demoClock.offset = at.timeIntervalSince(Date())
            desk.tick()
            return ["ok": true]
        case "ui":
            onUI?(req["show"] as? String ?? "")
            return ["ok": true]
        case "end":
            if let real = realDesk {
                desk = real
                realDesk = nil
                demoClock.offset = 0
                onChange?()
            }
            return ["ok": true]
        default:
            return error("demo op is begin, set_clock, ui or end.")
        }
    }

    public func breakpoint(_ b: Breakpoint) {
        onBreakpoint?(b)
        desk.breakpoint(b)
        if desk.briefing != nil { onShowBriefing?() }
    }

    public func metrics() -> [MetricRow] {
        let log = store?.log(since: Date().addingTimeInterval(-28 * 86_400), limit: 100_000) ?? desk.recentLog
        let threads = store?.threads(since: Date().addingTimeInterval(-28 * 86_400)) ?? Array(desk.threads.values)
        let checks = store?.get("self_checks", as: [Date: Bool].self) ?? [:]
        return Metrics.compute(log: log, threads: threads, selfChecks: checks)
    }

    public func recordSelfCheck(_ yes: Bool) {
        var checks = store?.get("self_checks", as: [Date: Bool].self) ?? [:]
        checks[desk.now] = yes
        store?.put("self_checks", checks)
    }

    private func askPayload(_ reply: AgentReply, thread: String, agent: String) -> [String: Any] {
        var out = Wire.askReply(reply, thread: thread)
        let m = desk.messages(for: agent)
        if !m.isEmpty { out["messages"] = Wire.messages(m) }
        return out
    }

    private func error(_ message: String) -> [String: Any] { ["ok": false, "error": message] }

    public func status() -> [String: Any] {
        let p = desk.presentation
        var out: [String: Any] = [
            "ok": true,
            "mode": desk.settings.mode.rawValue,
            "paused": desk.isPaused,
            "attention": desk.attention.rawValue,
            "presentation": [
                "mode": p.mode.rawValue, "held": p.held, "glow_count": p.glowCount, "warmth": p.warmth,
                "card_thread": p.cardThread ?? NSNull(), "hidden": p.hidden, "breakthrough": p.breakthrough,
            ] as [String: Any],
            "agents": desk.agents.values.sorted { $0.updatedAt > $1.updatedAt }.map(Wire.encode),
            "open": desk.openLoops.map(Wire.encode),
            "rules": desk.rules.count,
        ]
        if let b = desk.briefing { out["briefing"] = Wire.encode(b) }
        if let id = p.cardThread, let t = desk.threads[id] { out["card"] = Wire.encode(t) }
        return out
    }

    private func action(_ req: [String: Any]) -> [String: Any] {
        let name = req["action"] as? String ?? ""
        let id = req["thread"] as? String ?? ""
        let text = req["text"] as? String
        let needsThread: Set<String> = ["approve", "deny", "answer", "confirm", "correct", "later", "terminal", "dismiss", "undo"]
        if needsThread.contains(name), desk.threads[id] == nil { return error("No thread \(id).") }
        switch name {
        case "approve": desk.approve(id)
        case "deny": desk.deny(id, reason: text)
        case "answer": desk.answer(id, text: text ?? "")
        case "confirm": desk.confirmGuess(id)
        case "correct": desk.correctGuess(id, text: text ?? "")
        case "later": desk.later(id)
        case "terminal": desk.answerInTerminal(id)
        case "dismiss": desk.dismiss(id)
        case "undo": desk.undo(id)
        case "close_briefing": desk.closeBriefing()
        case "close_card": desk.closeCard()
        case "feedback":
            guard let f = (text ?? req["feedback"] as? String).flatMap(Feedback.init) else { return error("feedback is good_timing, too_early or should_have_told_me.") }
            return ["ok": true, "note": desk.feedback(f, thread: id.isEmpty ? nil : id)]
        case "mode":
            guard let m = (text ?? req["mode"] as? String).flatMap(KairoMode.init) else { return error("mode is shadow or live.") }
            desk.settings.mode = m
        case "pause":
            let minutes = Double(text ?? "") ?? 60
            desk.settings.pausedUntil = desk.now.addingTimeInterval(minutes * 60)
        case "resume":
            desk.settings.pausedUntil = nil
        case "promote":
            guard let agent = req["agent"] as? String, let type = req["question_type"] as? String else { return error("promote needs agent and question_type.") }
            desk.promote(agent: agent, type: type)
        case "save_card":
            let c = desk.context
            desk.saveCard(app: c.appName ?? "Your work", windowTitle: c.windowTitle, repo: c.repo, note: text)
        case "self_check":
            recordSelfCheck(text == "yes")
        default:
            return error("Unknown action “\(name)”.")
        }
        return ["ok": true]
    }

    private func rules(_ req: [String: Any]) -> [String: Any] {
        switch req["op"] as? String ?? "list" {
        case "add":
            guard let r = Wire.decode(Rule.self, req["rule"]) else { return error("Unreadable rule.") }
            desk.addRule(r)
            return ["ok": true, "rule": Wire.encode(r)]
        case "remove":
            let id = req["id"] as? String ?? ""
            guard desk.rules.contains(where: { $0.id == id }) else { return error("No rule \(id).") }
            desk.removeRule(id)
            return ["ok": true]
        default:
            return ["ok": true, "rules": desk.rules.map(Wire.encode)]
        }
    }
}
