import Foundation

/// What Kairo sends back to an agent.
public enum AgentReply: Equatable, Sendable {
    case answer(String, source: ResolvedBy)
    case proceedOnGuess
    case wait
    case allow
    case deny(String)
    /// No decision: the agent's own prompt takes over.
    case passthrough
    /// Stop hook: continue the session with the user's reply.
    case continueWith(String)
}

public struct StatusReport: Codable, Sendable {
    public var agent: AgentRef
    public var thread: String?
    public var status: ThreadState
    public var title: String
    public var topic: String?
    public var detail: String?
    public var cwd: String?
    public var deadline: Date?

    public init(agent: AgentRef, thread: String? = nil, status: ThreadState, title: String, topic: String? = nil,
                detail: String? = nil, cwd: String? = nil, deadline: Date? = nil) {
        self.agent = agent
        self.thread = thread
        self.status = status
        self.title = title
        self.topic = topic
        self.detail = detail
        self.cwd = cwd
        self.deadline = deadline
    }
}

public struct AskRequest: Codable, Sendable {
    public var agent: AgentRef
    public var thread: String?
    public var question: String
    public var topic: String?
    public var bestGuess: String?
    public var blocked: Bool?
    public var options: [String]?
    public var questionType: String?
    public var destructive: Bool?
    public var cwd: String?
    public var deadline: Date?
    public var waitSeconds: Double?

    public init(agent: AgentRef, thread: String? = nil, question: String, topic: String? = nil, bestGuess: String? = nil,
                blocked: Bool? = nil, options: [String]? = nil, questionType: String? = nil, destructive: Bool? = nil,
                cwd: String? = nil, deadline: Date? = nil, waitSeconds: Double? = nil) {
        self.agent = agent
        self.thread = thread
        self.question = question
        self.topic = topic
        self.bestGuess = bestGuess
        self.blocked = blocked
        self.options = options
        self.questionType = questionType
        self.destructive = destructive
        self.cwd = cwd
        self.deadline = deadline
        self.waitSeconds = waitSeconds
    }
}

public struct LogEntry: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case arrived, routed, released, resolved, breakthrough, breakpoint, feedback, attention, rule, undo, draft, card, check
    }

    public var at: Date
    public var kind: Kind
    public var thread: String?
    public var agent: String?
    public var text: String
    public var attention: AttentionState?
    public var route: Route?
    public var shadow: Bool
}

public struct BriefingItem: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case blocked, deadline, guess, handled, failed, finished, offer, card
    }

    public var id: String
    public var kind: Kind
    public var line: String
    public var waited: TimeInterval
}

public struct Briefing: Codable, Hashable, Sendable {
    public var id: String
    public var at: Date
    public var trigger: Breakpoint
    public var why: String
    public var lead: String
    public var headline: String
    public var items: [BriefingItem]
}

public enum NotchMode: String, Codable, Sendable {
    case dark, dot, glow, card, briefing, silent
}

public struct NotchPresentation: Equatable, Sendable {
    public var mode: NotchMode
    public var held: Int
    public var glowCount: Int
    /// 0 is neutral, 1 is full amber: the oldest wait against the max hold.
    public var warmth: Double
    public var cardThread: String?
    public var hidden: Bool
    public var shadow: Bool
    public var breakthrough: Bool
}

public enum Feedback: String, Codable, Sendable, CaseIterable {
    case goodTiming = "good_timing"
    case tooEarly = "too_early"
    case shouldHaveToldMe = "should_have_told_me"

    public var label: String {
        switch self {
        case .goodTiming: "Good timing"
        case .tooEarly: "Too early"
        case .shouldHaveToldMe: "Should have told me"
        }
    }
}

public struct AgentStatus: Codable, Hashable, Identifiable, Sendable {
    public var agent: AgentRef
    public var cwd: String?
    public var state: ThreadState
    public var line: String
    public var since: Date
    public var updatedAt: Date
    public var ended: Bool
    public var id: String { agent.id }
}

public protocol Drafter: AnyObject {
    func draft(ask: Ask, agent: AgentRef, cwd: String?, context: WorkContext, history: [String],
               completion: @escaping (Draft?) -> Void)
}

private struct Waiter {
    var reply: (AgentReply) -> Void
    var until: Date?
    var onExpiry: AgentReply
    var hook: Bool
}

/// The thread queue and the scheduler: every event becomes a thread, is triaged,
/// and is held, delivered or answered. Main-thread only.
public final class Desk {
    public var settings: KairoSettings { didSet { engineSettingsChanged?(settings); onConfig?() } }
    public private(set) var rules: [Rule]
    public private(set) var ladder: Ladder
    public private(set) var threads: [String: AgentThread] = [:]
    public private(set) var agents: [String: AgentStatus] = [:]
    public private(set) var attention: AttentionState = .lightWork
    public private(set) var context = WorkContext()
    public private(set) var briefing: Briefing?
    public private(set) var cardQueue: [String] = []
    public private(set) var cards: [CircleBackCard] = []
    public private(set) var recentLog: [LogEntry] = []
    public private(set) var lastCommands: [String: String] = [:]

    public var drafter: Drafter?
    public let clock: () -> Date
    public var onChange: (() -> Void)?
    public var onThread: ((AgentThread) -> Void)?
    public var onLog: ((LogEntry) -> Void)?
    public var onConfig: (() -> Void)?
    public var engineSettingsChanged: ((KairoSettings) -> Void)?

    private var waiters: [String: Waiter] = [:]
    private var outbox: [String: [AgentMessage]] = [:]
    private var sessionNames: [String: String] = [:]
    private var lastBusy: AttentionState = .deepFocus
    private var briefedOffers: Set<String> = []
    private var awaitingDraft: Set<String> = []

    public init(settings: KairoSettings = KairoSettings(), rules: [Rule] = [], ladder: Ladder = Ladder(),
                clock: @escaping () -> Date = Date.init) {
        self.settings = settings
        self.rules = rules
        self.ladder = ladder
        self.clock = clock
    }

    public var now: Date { clock() }
    public var isShadow: Bool { settings.mode == .shadow }
    public var isPaused: Bool { (settings.pausedUntil ?? .distantPast) > now }

    // MARK: - Restore

    public func restore(threads saved: [AgentThread], cards saved2: [CircleBackCard]) {
        for var t in saved {
            // Kairo restarted while a hook was waiting: that prompt is back in the terminal.
            if t.awaitingYou, let k = t.ask?.kind, k == .permission || k == .followUp {
                t.resolution = Resolution(kind: .elsewhere, by: .terminal, at: now)
            }
            threads[t.id] = t
        }
        cards = saved2
    }

    // MARK: - Inbound: report_status

    @discardableResult
    public func report(_ r: StatusReport) -> (thread: String, messages: [AgentMessage]) {
        let at = now
        touchAgent(r.agent, cwd: r.cwd, state: r.status, line: r.title)
        var t: AgentThread
        if let id = r.thread, let existing = threads[id] {
            t = existing
        } else if let existing = latestOpen(agentId: r.agent.id) {
            t = existing
        } else {
            t = AgentThread(agent: r.agent, title: r.title, topic: r.topic, detail: r.detail, state: r.status, cwd: r.cwd,
                            at: at, deadline: r.deadline)
        }
        let was = t.state
        t.title = r.title
        t.topic = r.topic ?? r.title
        t.detail = r.detail ?? t.detail
        t.cwd = r.cwd ?? t.cwd
        t.deadline = r.deadline ?? t.deadline
        t.updatedAt = at
        t.state = r.status
        if r.status == .needsYou, was != .needsYou { t.needsYouSince = at; t.resolution = nil; t.deliveredAt = nil; t.briefedAt = nil }
        if r.status == .working, was == .needsYou, t.resolution == nil {
            // The agent moved on: whatever it needed was answered somewhere else.
            t.resolution = Resolution(kind: .elsewhere, by: .agent, at: at)
            dropCard(t.id)
        }
        if r.status == .done || r.status == .failed { t.deliveredAt = nil; t.briefedAt = nil; t.resolution = nil }
        if r.status == .working && !t.toConfirm {
            t.route = .tracked
            put(t)
        } else {
            arrive(t, reply: nil, hook: false)
        }
        changed()
        return (t.id, drain(r.agent.id))
    }

    // MARK: - Inbound: ask

    /// Returns the thread id. `reply` is called once: now, or when the user answers.
    @discardableResult
    public func ask(_ a: AskRequest, reply: @escaping (AgentReply) -> Void) -> String {
        let at = now
        if let id = a.thread, let t = threads[id] {
            if t.resolution == nil, !t.toConfirm { touchAgent(a.agent, cwd: a.cwd ?? t.cwd, state: .needsYou, line: t.ask?.question ?? t.title) }
            if let r = t.resolution, let out = agentReply(for: r, thread: t) {
                reply(out)
            } else if let w = a.waitSeconds, w > 0 {
                waiters[id] = Waiter(reply: reply, until: at.addingTimeInterval(w), onExpiry: .wait, hook: false)
            } else {
                reply(t.toConfirm ? .proceedOnGuess : .wait)
            }
            return id
        }
        let blocked = a.blocked ?? (a.bestGuess == nil)
        let ask = Ask(kind: .question, question: a.question, bestGuess: a.bestGuess, blocked: blocked,
                      options: a.options ?? [], questionType: a.questionType ?? "question",
                      destructive: a.destructive ?? Safety.isDestructive(tool: nil, command: nil, text: a.question))
        let t = AgentThread(agent: a.agent, title: a.question, topic: a.topic ?? Format.clip(a.question, 60),
                            state: .needsYou, cwd: a.cwd, at: at, deadline: a.deadline, ask: ask)
        let wait = a.waitSeconds ?? 0
        let id = t.id
        touchAgent(a.agent, cwd: a.cwd, state: .needsYou, line: a.question)
        arrive(t, reply: { [weak self] r in
            guard let self else { return reply(r) }
            if r == .wait, wait > 0, self.threads[id]?.awaitingYou == true {
                self.waiters[id] = Waiter(reply: reply, until: at.addingTimeInterval(wait), onExpiry: .wait, hook: false)
            } else {
                reply(r)
            }
        }, hook: false)
        changed()
        return t.id
    }

    // MARK: - Inbound: hook events (Claude Code, Codex)

    @discardableResult
    public func hook(source: AgentKind, payload: [String: Any], reply: @escaping (AgentReply) -> Void) -> String? {
        let event = payload["hook_event_name"] as? String ?? ""
        let session = payload["session_id"] as? String ?? "unknown"
        let cwd = payload["cwd"] as? String
        let key = "\(source.rawValue):\(session)"
        let agent = AgentRef(id: key, name: sessionName(key, cwd: cwd), kind: source)
        let at = now
        var id: String?

        switch event {
        case "SessionStart":
            touchAgent(agent, cwd: cwd, state: .working, line: "Started")
            log(.arrived, nil, agent, "Session started in \(cwd.map(Repo.name) ?? "a folder")")
            reply(.passthrough)

        case "PermissionRequest":
            settle(session: key, except: nil)
            let tool = payload["tool_name"] as? String ?? "a tool"
            let input = payload["tool_input"] as? [String: Any] ?? [:]
            let (question, topic, command) = Self.describe(tool: tool, input: input)
            let destructive = Safety.isDestructive(tool: tool, command: command)
            var type = "permission:\(tool)"
            if let command, let cat = Safety.category(of: command) { type += ":\(cat.rawValue)" }
            let ask = Ask(kind: .permission, question: question, blocked: true, options: ["Approve", "Deny"],
                          questionType: type, tool: tool, command: command, destructive: destructive)
            var t = AgentThread(agent: agent, title: question, topic: topic, detail: input["description"] as? String,
                                state: .needsYou, cwd: cwd, sessionKey: key, at: at, ask: ask)
            t.id = AgentThread.newId()
            touchAgent(agent, cwd: cwd, state: .needsYou, line: question)
            id = t.id
            arrive(t, reply: reply, hook: true)

        case "Notification":
            let type = payload["notification_type"] as? String ?? ""
            let message = payload["message"] as? String ?? "Needs your attention"
            switch type {
            case "permission_prompt", "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input":
                if hasWaitingThread(session: key) { break }
                let ask = Ask(kind: .permission, question: message, blocked: true, questionType: "prompt:\(type)")
                let t = AgentThread(agent: agent, title: message, topic: Format.clip(message, 60), state: .needsYou,
                                    cwd: cwd, sessionKey: key, at: at, ask: ask)
                touchAgent(agent, cwd: cwd, state: .needsYou, line: message)
                id = t.id
                arrive(t, reply: nil, hook: false)
            case "idle_prompt":
                if threads.values.contains(where: { $0.sessionKey == key && $0.isOpen }) { break }
                let t = AgentThread(agent: agent, title: "Finished and waiting for you", topic: "its turn",
                                    state: .done, cwd: cwd, sessionKey: key, at: at)
                id = t.id
                arrive(t, reply: nil, hook: false)
            case "agent_completed":
                let t = AgentThread(agent: agent, title: Format.firstSentence(message), state: .done, cwd: cwd,
                                    sessionKey: key, at: at)
                id = t.id
                arrive(t, reply: nil, hook: false)
            default:
                break
            }
            reply(.passthrough)

        case "Stop", "SubagentStop":
            settle(session: key, except: nil)
            if event == "SubagentStop" || (payload["stop_hook_active"] as? Bool) == true {
                reply(.passthrough)
                break
            }
            let last = payload["last_assistant_message"] as? String ?? ""
            if let q = Self.closingQuestion(last) {
                let ask = Ask(kind: .followUp, question: q, blocked: true, questionType: "follow_up")
                let t = AgentThread(agent: agent, title: q, topic: Format.clip(q, 70), detail: Format.clip(last, 600),
                                    state: .needsYou, cwd: cwd, sessionKey: key, at: at, ask: ask)
                touchAgent(agent, cwd: cwd, state: .needsYou, line: q)
                id = t.id
                arrive(t, reply: reply, hook: true)
            } else {
                let line = last.isEmpty ? "Finished its turn" : Format.firstSentence(last)
                touchAgent(agent, cwd: cwd, state: .done, line: line)
                if var t = threads.values.first(where: { $0.sessionKey == key && $0.state == .done && $0.isOpen }) {
                    t.title = line
                    t.topic = line
                    t.detail = last.isEmpty ? nil : Format.clip(last, 600)
                    t.updatedAt = at
                    put(t)
                    id = t.id
                } else {
                    let t = AgentThread(agent: agent, title: line, detail: last.isEmpty ? nil : Format.clip(last, 600),
                                        state: .done, cwd: cwd, sessionKey: key, at: at)
                    id = t.id
                    arrive(t, reply: nil, hook: false)
                }
                reply(.passthrough)
            }

        case "SessionEnd":
            settle(session: key, except: nil)
            for (tid, w) in waiters where threads[tid]?.sessionKey == key {
                w.reply(.passthrough)
                waiters[tid] = nil
            }
            if var a = agents[key] { a.ended = true; a.updatedAt = at; agents[key] = a }
            reply(.passthrough)

        default:
            reply(.passthrough)
        }
        changed()
        return id
    }

    /// The hook process went away (the user answered in the terminal, or the agent was stopped).
    public func peerClosed(thread id: String) {
        guard waiters.removeValue(forKey: id) != nil, var t = threads[id], t.awaitingYou else { return }
        t.resolution = Resolution(kind: .elsewhere, by: .terminal, at: now)
        put(t)
        dropCard(id)
        log(.resolved, t, nil, "Answered in the terminal")
        changed()
    }

    // MARK: - Context and breakpoints

    public func setAttention(_ a: AttentionState, context c: WorkContext) {
        if a != attention {
            log(.attention, nil, nil, a.label)
            if a == .deepFocus || a == .lightWork || a == .inMeeting || a == .away { lastBusy = a }
        }
        let enteredTerminal = WorkApps.isTerminal(c.bundleId) && !WorkApps.isTerminal(context.bundleId)
        attention = a
        context = c
        if enteredTerminal {
            // A success metric: how often you still go and look for yourself.
            if agents.values.contains(where: { !$0.ended && $0.agent.kind.isCoding }) { log(.check, nil, nil, "Checked a terminal") }
            handBackFollowUps()
        }
        tick()
    }

    /// The user's own shell reported a command (from `kairo mark --after`).
    public func noteCommand(_ command: String, cwd: String?) {
        if let cwd { lastCommands[Repo.root(of: cwd) ?? cwd] = Format.clip(command, 80) }
    }

    public func breakpoint(_ b: Breakpoint) {
        let at = now
        log(.breakpoint, nil, nil, b.why)
        if attention == .inMeeting && b != .meetingEnded { return }
        var items: [AgentThread] = threads.values.filter { t in
            guard t.briefedAt == nil else { return false }
            if t.route == .handled { return true }
            if t.toConfirm { return true }
            guard t.isOpen, t.deliveredAt == nil else { return false }
            return t.route == .hold || t.route == .briefing || t.route == .glow
        }
        items.sort(by: briefingOrder(at))
        let offers = ladder.eligible(threshold: settings.autonomyThreshold).filter { !briefedOffers.contains(Ladder.key(agent: $0.agent, type: $0.questionType)) }
        guard !items.isEmpty || !offers.isEmpty else { return }

        if isShadow {
            let b2 = composeBriefing(items, offers: offers, trigger: b, at: at)
            for var t in items { t.briefedAt = at; put(t) }
            log(.released, nil, nil, "Would release \(items.count) at a breakpoint (\(b.why.lowercased())): \(b2.headline)")
            changed()
            return
        }

        if items.count == 1, offers.isEmpty, var only = items.first, only.awaitingYou {
            only.deliveredAt = at
            only.briefedAt = at
            only.why = b.why
            put(only)
            enqueueCard(only.id)
            log(.released, only, nil, "Released at a breakpoint: \(b.why)")
            changed()
            return
        }
        let brief = composeBriefing(items, offers: offers, trigger: b, at: at)
        for var t in items {
            t.briefedAt = at
            if t.awaitingYou { t.deliveredAt = at }
            if t.state == .done || t.state == .failed { t.deliveredAt = at }
            put(t)
        }
        for o in offers { briefedOffers.insert(Ladder.key(agent: o.agent, type: o.questionType)) }
        briefing = brief
        log(.released, nil, nil, brief.headline)
        changed()
    }

    /// Deadlines, max hold time and waiters that ran out.
    public func tick() {
        let at = now
        for (id, w) in waiters {
            if let until = w.until, until <= at {
                waiters[id] = nil
                w.reply(w.onExpiry)
                if w.hook, var t = threads[id], t.awaitingYou {
                    t.resolution = Resolution(kind: .elsewhere, by: .terminal, at: at)
                    put(t)
                    dropCard(id)
                    log(.resolved, t, nil, "Handed back to the terminal after the hold limit")
                }
            }
        }
        for t in threads.values where t.awaitingYou && t.deliveredAt == nil && (t.route == .hold || t.route == .briefing || t.route == .glow) {
            let d = Triage.decide(t, attention: attention, context: context, settings: settings, now: at)
            if d.route == .breakthrough {
                var u = t
                u.route = .breakthrough
                u.why = d.why
                if !isShadow { u.deliveredAt = at; enqueueCard(u.id) }
                put(u)
                log(.breakthrough, u, nil, (isShadow ? "Would break through: " : "Broke through: ") + d.why)
            } else if d.route == .askNow && t.route == .hold {
                // Relevance changed: you opened the repo this is about.
                var u = t
                u.route = .askNow
                u.why = d.why
                if !isShadow { u.deliveredAt = at; enqueueCard(u.id) }
                put(u)
                log(.routed, u, nil, (isShadow ? "Would ask now: " : "Asked now: ") + d.why)
            }
        }
        changed()
    }

    // MARK: - User actions

    public func approve(_ id: String) {
        resolve(id, Resolution(kind: .approved, by: .you, at: now))
    }

    public func deny(_ id: String, reason: String? = nil) {
        resolve(id, Resolution(kind: .denied, text: reason, by: .you, at: now))
    }

    public func answer(_ id: String, text: String) {
        guard let t = threads[id] else { return }
        let edited = t.draft.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) != text.trimmingCharacters(in: .whitespacesAndNewlines) } ?? false
        if let ask = t.ask, t.draft != nil {
            let became = ladder.record(agent: ladderAgent(t), type: ask.questionType, destructive: ask.destructive,
                                       unchanged: !edited, threshold: settings.autonomyThreshold)
            log(.draft, t, nil, edited ? "Draft edited before sending" : "Draft sent unchanged")
            if became { log(.draft, t, nil, "Eligible to answer “\(ask.questionType)” on its own") }
            onConfig?()
        }
        resolve(id, Resolution(kind: .answered, text: text, by: .you, at: now, edited: edited))
    }

    public func confirmGuess(_ id: String) {
        guard var t = threads[id] else { return }
        t.toConfirm = false
        t.resolution = Resolution(kind: .confirmed, by: .you, at: now)
        t.updatedAt = now
        put(t)
        dropCard(id)
        post(t, "The user confirmed your guess: \(t.ask?.bestGuess ?? "go ahead").")
        log(.resolved, t, nil, "Guess confirmed")
        changed()
    }

    public func correctGuess(_ id: String, text: String) {
        guard var t = threads[id] else { return }
        t.toConfirm = false
        t.resolution = Resolution(kind: .answered, text: text, by: .you, at: now, edited: true)
        put(t)
        dropCard(id)
        post(t, "The user corrected your guess on “\(t.ask?.question ?? t.title)”: \(text)")
        log(.resolved, t, nil, "Guess corrected")
        changed()
    }

    /// "Later": back to the queue until the next breakpoint.
    public func later(_ id: String) {
        guard var t = threads[id] else { return }
        t.deliveredAt = nil
        t.briefedAt = nil
        t.route = t.awaitingYou ? .hold : .briefing
        t.why = "You said later"
        put(t)
        dropCard(id)
        log(.routed, t, nil, "Deferred to the next break")
        changed()
    }

    /// Hand a held hook back so the agent's own prompt shows in the terminal.
    public func answerInTerminal(_ id: String) {
        if let w = waiters.removeValue(forKey: id) { w.reply(.passthrough) }
        guard var t = threads[id] else { return }
        t.resolution = Resolution(kind: .elsewhere, by: .terminal, at: now)
        put(t)
        dropCard(id)
        log(.resolved, t, nil, "Handed back to the terminal")
        changed()
    }

    public func dismiss(_ id: String) {
        guard var t = threads[id] else { return }
        if t.awaitingYou {
            t.resolution = Resolution(kind: .dismissed, by: .you, at: now)
            if let w = waiters.removeValue(forKey: id) { w.reply(.passthrough) }
        }
        t.deliveredAt = t.deliveredAt ?? now
        t.briefedAt = t.briefedAt ?? now
        t.toConfirm = false
        put(t)
        dropCard(id)
        changed()
    }

    /// Every answer Kairo gave is undoable: the agent is told, and the pair drops back to drafts.
    public func undo(_ id: String) {
        guard var t = threads[id], let r = t.resolution, r.undoable else { return }
        if r.by == .kairo, let ask = t.ask { ladder.undo(agent: ladderAgent(t), type: ask.questionType); onConfig?() }
        post(t, "The user withdrew the answer Kairo gave (“\(r.text ?? "")”). Don't rely on it; ask again with ask().")
        t.resolution = nil
        t.route = .hold
        t.deliveredAt = nil
        t.briefedAt = nil
        t.why = "You undid Kairo's answer"
        t.needsYouSince = now
        put(t)
        log(.undo, t, nil, "Undid “\(r.text ?? "")”")
        changed()
    }

    /// One thread delivered at a time from the briefing: mark the briefing gone.
    public func closeBriefing() {
        guard let b = briefing else { return }
        for item in b.items {
            guard var t = threads[item.id] else { continue }
            if t.awaitingYou {
                // Still blocked: back in the queue, so its deadline and the max hold still apply.
                guard !cardQueue.contains(t.id) else { continue }
                t.deliveredAt = nil
                t.briefedAt = nil
                t.route = .hold
                t.why = "Still waiting after the briefing"
                put(t)
            } else if !t.toConfirm {
                t.deliveredAt = t.deliveredAt ?? now
                put(t)
            }
        }
        briefing = nil
        changed()
    }

    public func closeCard() {
        if let first = cardQueue.first { cardQueue.removeFirst(); if var t = threads[first], !t.awaitingYou { t.deliveredAt = t.deliveredAt ?? now; put(t) } }
        changed()
    }

    /// Glow items seen on hover.
    public func markGlowSeen() {
        for var t in threads.values where t.route == .glow && t.deliveredAt == nil {
            t.deliveredAt = now
            put(t)
        }
        changed()
    }

    @discardableResult
    public func feedback(_ f: Feedback, thread: String? = nil) -> String {
        var s = settings
        var note: String
        switch f {
        case .goodTiming:
            note = "Noted. Kairo keeps this timing."
        case .tooEarly:
            s.pauseBreakpointSeconds = min(240, s.pauseBreakpointSeconds + 15)
            s.betweenTasksSeconds = max(60, s.betweenTasksSeconds - 15)
            note = "Kairo now waits for a \(Int(s.pauseBreakpointSeconds)) s pause before calling it a break."
        case .shouldHaveToldMe:
            s.maxHoldMinutes = max(10, s.maxHoldMinutes - 3)
            note = "Blocked agents now break through after \(Int(s.maxHoldMinutes)) min."
        }
        settings = s
        log(.feedback, thread.flatMap { threads[$0] }, nil, "\(f.label). \(note)")
        changed()
        return note
    }

    // MARK: - Rules and ladder

    public func addRule(_ r: Rule) {
        rules.append(r)
        log(.rule, nil, nil, "Added rule: \(r.sentence)")
        onConfig?()
        // A new rule applies to what's already waiting.
        for t in threads.values where t.awaitingYou {
            if r.matches(t) { applyRuleToWaiting(r, t) }
        }
        changed()
    }

    public func removeRule(_ id: String) {
        rules.removeAll { $0.id == id }
        onConfig?()
        changed()
    }

    public func setRules(_ rs: [Rule]) {
        rules = rs
        onConfig?()
        changed()
    }

    public func promote(agent: String, type: String) {
        if ladder.promote(agent: agent, type: type) {
            log(.draft, nil, nil, "Allowed Kairo to answer “\(type)” for \(agent) on its own")
            onConfig?()
            changed()
        }
    }

    public func setLevel(agent: String, type: String, level: AutonomyLevel) {
        ladder.set(agent: agent, type: type, level: level)
        onConfig?()
        changed()
    }

    // MARK: - Circle-back cards

    public func saveCard(app: String, windowTitle: String?, repo: String?, note: String? = nil) {
        let cmd = repo.flatMap { lastCommands[Repo.root(of: $0) ?? $0] }
        let c = CircleBackCard(at: now, app: app, windowTitle: windowTitle, repo: repo, lastCommand: cmd, note: note)
        cards.insert(c, at: 0)
        if cards.count > 40 { cards.removeLast(cards.count - 40) }
        log(.card, nil, nil, "Saved where you left off: \(c.line)")
        onConfig?()
        changed()
    }

    public func annotateCard(_ id: String, note: String) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[i].note = note
        onConfig?()
        changed()
    }

    public func closeLoop(card id: String) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[i].closed = true
        onConfig?()
        changed()
    }

    // MARK: - Reading state

    public var presentation: NotchPresentation {
        let at = now
        let hidden = attention == .inMeeting
        let live = !isShadow
        let held = threads.values.filter { $0.awaitingYou && $0.deliveredAt == nil && $0.route == .hold }
        let glows = threads.values.filter { $0.isOpen && $0.deliveredAt == nil && $0.route == .glow }
        let waits = (held + glows).map { $0.waited(at: at) }.max() ?? 0
        let warmth = min(1, waits / max(60, settings.maxHold))
        var p = NotchPresentation(mode: .dark, held: live ? held.count : 0, glowCount: live ? glows.count : 0,
                                  warmth: warmth, cardThread: nil, hidden: hidden, shadow: !live, breakthrough: false)
        guard live else { return p }
        if let id = cardQueue.first, let t = threads[id] {
            p.cardThread = id
            p.breakthrough = t.route == .breakthrough
            p.mode = hidden ? .silent : .card
            return p
        }
        if briefing != nil {
            p.mode = hidden ? .silent : .briefing
            return p
        }
        if !held.isEmpty { p.mode = .dot; return p }
        if !glows.isEmpty { p.mode = .glow; return p }
        return p
    }

    /// Everything open, longest wait first: the "open loops" view.
    public var openLoops: [AgentThread] {
        let at = now
        return threads.values.filter { $0.isOpen }.sorted(by: briefingOrder(at))
    }

    public var heldThreads: [AgentThread] {
        threads.values.filter { $0.awaitingYou && $0.deliveredAt == nil && $0.route == .hold }
            .sorted { $0.waited(at: now) > $1.waited(at: now) }
    }

    public var glowThreads: [AgentThread] {
        threads.values.filter { $0.isOpen && $0.deliveredAt == nil && $0.route == .glow }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    public func canAnswerInPlace(_ id: String) -> Bool {
        guard let t = threads[id], t.awaitingYou, let ask = t.ask else { return false }
        if ask.kind == .question { return true }
        return waiters[id] != nil
    }

    public func messages(for agentId: String) -> [AgentMessage] { drain(agentId) }

    // MARK: - Internals

    private func arrive(_ thread: AgentThread, reply: ((AgentReply) -> Void)?, hook: Bool) {
        var t = thread
        let at = now
        t.attentionAtArrival = attention
        log(.arrived, t, nil, "\(t.state.label): \(t.title)")

        if let rule = rules.first(where: { $0.matches(t) }) {
            if applyRule(rule, to: &t, reply: reply) { return }
        }

        var d = Triage.decide(t, attention: attention, context: context, settings: settings, now: at)
        if isPaused, d.route == .askNow { d.route = .hold; d.why = "Kairo is paused" }
        if isPaused, d.route == .glow { d.route = .briefing; d.why = "Kairo is paused" }

        // Ask protocol: an agent with a guess and a busy user proceeds on the guess.
        if let ask = t.ask, ask.kind == .question, !ask.blocked, let guess = ask.bestGuess, !ask.destructive,
           d.route == .hold || d.route == .briefing, !isShadow {
            t.toConfirm = true
            t.state = .working
            t.route = .briefing
            t.why = "\(d.why); it went ahead on its guess"
            t.resolution = nil
            put(t)
            touchAgent(t.agent, cwd: t.cwd, state: .working, line: "Going ahead on its guess: \(guess)")
            log(.routed, t, nil, "Proceed on guess: \(guess)")
            reply?(.proceedOnGuess)
            maybeDraft(t)
            return
        }

        t.route = d.route
        t.why = d.why
        if isShadow {
            put(t)
            log(.routed, t, nil, "Would \(shadowVerb(d.route)): \(d.why)")
            if hook {
                reply?(.passthrough)
            } else if t.ask?.kind == .question {
                // Agents that ask Kairo directly still get asked: shadow mode changes nothing about timing.
                t.deliveredAt = at
                put(t)
                enqueueCard(t.id, force: true)
                reply?(.wait)
            }
            return
        }

        let autonomous = t.ask.map { a in
            settings.answersEnabled && drafter != nil && a.kind != .permission &&
                ladder.level(agent: ladderAgent(t), type: a.questionType, destructive: a.destructive) == .autonomous
        } ?? false

        switch d.route {
        case .askNow, .breakthrough:
            t.deliveredAt = autonomous ? nil : at
            put(t)
            if !autonomous { enqueueCard(t.id) }
        default:
            put(t)
        }
        log(.routed, t, nil, "\(d.route.label): \(d.why)")

        if let reply {
            if hook {
                // Under the 30 min hook timeout we install, so the terminal prompt always comes back.
                waiters[t.id] = Waiter(reply: reply, until: at.addingTimeInterval(28 * 60),
                                       onExpiry: .passthrough, hook: true)
            } else {
                // The caller re-registers as a waiter if it asked to wait.
                reply(.wait)
            }
        }
        if t.ask != nil { maybeDraft(t, autonomous: autonomous) }
    }

    private func applyRule(_ rule: Rule, to t: inout AgentThread, reply: ((AgentReply) -> Void)?) -> Bool {
        let at = now
        if isShadow {
            log(.rule, t, nil, "Would \(rule.action.label.lowercased()) by your rule “\(rule.sentence)”")
            return false
        }
        bumpHits(rule.id)
        switch rule.action {
        case .approve:
            t.resolution = Resolution(kind: .approved, by: .rule, ruleId: rule.id, at: at)
            reply?(.allow)
        case .deny:
            t.resolution = Resolution(kind: .denied, text: "Denied by your rule", by: .rule, ruleId: rule.id, at: at)
            reply?(.deny("Denied by the user's Kairo rule: \(rule.sentence)"))
        case .answer:
            let text = rule.answer ?? "Yes"
            t.resolution = Resolution(kind: .answered, text: text, by: .rule, ruleId: rule.id, at: at)
            reply?(.answer(text, source: .rule))
        case .proceed:
            t.resolution = Resolution(kind: .proceedOnGuess, text: t.ask?.bestGuess, by: .rule, ruleId: rule.id, at: at)
            reply?(.proceedOnGuess)
        case .hold, .brief:
            return false
        }
        t.route = .handled
        t.why = "Your rule: \(rule.sentence)"
        put(t)
        log(.rule, t, nil, "Handled by your rule “\(rule.sentence)”")
        return true
    }

    private func applyRuleToWaiting(_ rule: Rule, _ t0: AgentThread) {
        var t = t0
        let w = waiters.removeValue(forKey: t.id)
        if applyRule(rule, to: &t, reply: w?.reply) {
            dropCard(t.id)
        } else if let w {
            waiters[t.id] = w
        }
    }

    private func maybeDraft(_ t: AgentThread, autonomous: Bool = false) {
        guard settings.answersEnabled, let drafter, let ask = t.ask, ask.kind != .permission else { return }
        let level = ladder.level(agent: ladderAgent(t), type: ask.questionType, destructive: ask.destructive)
        guard level >= .drafts else { return }
        awaitingDraft.insert(t.id)
        let history = threads.values.filter { $0.ask?.questionType == ask.questionType && $0.resolution?.text != nil }
            .sorted { $0.updatedAt > $1.updatedAt }.prefix(5)
            .map { "Q: \($0.ask?.question ?? $0.title)\nA: \($0.resolution?.text ?? "")" }
        drafter.draft(ask: ask, agent: t.agent, cwd: t.cwd, context: context, history: Array(history)) { [weak self] draft in
            DispatchQueue.main.async { self?.draftArrived(t.id, draft, autonomous: autonomous) }
        }
    }

    private func draftArrived(_ id: String, _ draft: Draft?, autonomous: Bool) {
        awaitingDraft.remove(id)
        guard var t = threads[id] else { return }
        guard let draft else {
            if autonomous, t.awaitingYou, t.route == .askNow || t.route == .breakthrough { t.deliveredAt = now; put(t); enqueueCard(id) }
            return
        }
        t.draft = draft
        if autonomous, t.awaitingYou || t.toConfirm, draft.confidence >= 0.8 {
            t.toConfirm = false
            t.state = .needsYou
            t.resolution = Resolution(kind: .answered, text: draft.text, by: .kairo, at: now)
            t.route = .handled
            t.why = draft.rationale
            put(t)
            dropCard(id)
            if let w = waiters.removeValue(forKey: id) { w.reply(.answer(draft.text, source: .kairo)) }
            else { post(t, "Kairo answered for the user: \(draft.text)") }
            log(.resolved, t, nil, "Answered on its own: \(draft.text) (\(draft.rationale))")
        } else {
            if autonomous, t.awaitingYou, t.deliveredAt == nil, t.route == .askNow || t.route == .breakthrough {
                t.deliveredAt = now
                enqueueCard(id)
            }
            put(t)
            log(.draft, t, nil, "Drafted: \(draft.text)")
        }
        changed()
    }

    private func resolve(_ id: String, _ r: Resolution) {
        guard var t = threads[id] else { return }
        t.resolution = r
        t.updatedAt = r.at
        t.toConfirm = false
        put(t)
        dropCard(id)
        let out = agentReply(for: r, thread: t)
        if let w = waiters.removeValue(forKey: id) {
            w.reply(out ?? .passthrough)
        } else if let out, t.ask?.kind == .question {
            if case .answer(let text, _) = out { post(t, "Answer to “\(t.ask?.question ?? t.title)”: \(text)") }
        }
        log(.resolved, t, nil, "\(r.kind.rawValue.capitalized)\(r.text.map { ": \($0)" } ?? "")")
        resume(t, after: r)
        changed()
    }

    /// The agent is unblocked once nothing else of its own waits on you.
    private func resume(_ t: AgentThread, after r: Resolution) {
        let line: String
        let title = t.title.hasSuffix("?") ? String(t.title.dropLast()) : t.title
        switch r.kind {
        case .approved: line = "Approved: \(title)"
        case .denied: line = "Declined: \(title)"
        case .answered: line = "Got your answer: \(Format.clip(r.text ?? "", 60))"
        case .proceedOnGuess, .confirmed: line = "Going ahead on its guess"
        default: return
        }
        guard agents[t.agent.id]?.state == .needsYou,
              !threads.values.contains(where: { $0.agent.id == t.agent.id && $0.awaitingYou && $0.id != t.id }) else { return }
        touchAgent(t.agent, cwd: t.cwd, state: .working, line: line)
    }

    private func agentReply(for r: Resolution, thread t: AgentThread) -> AgentReply? {
        switch r.kind {
        case .approved: return t.ask?.kind == .permission ? .allow : .answer("Yes", source: r.by)
        case .denied: return t.ask?.kind == .permission ? .deny(r.text.map { "The user declined from Kairo: \($0)" } ?? "The user declined from Kairo.") : .answer("No", source: r.by)
        case .answered:
            if t.ask?.kind == .followUp { return .continueWith("The user replied from Kairo: \(r.text ?? "")") }
            return .answer(r.text ?? "", source: r.by)
        case .proceedOnGuess, .confirmed: return .proceedOnGuess
        case .dismissed, .elsewhere, .undone: return t.ask?.kind == .question ? .wait : .passthrough
        }
    }

    private func handBackFollowUps() {
        for (id, w) in waiters where threads[id]?.ask?.kind == .followUp {
            waiters[id] = nil
            w.reply(.passthrough)
            if var t = threads[id], t.awaitingYou {
                t.resolution = Resolution(kind: .elsewhere, by: .terminal, at: now)
                put(t)
                dropCard(id)
                log(.resolved, t, nil, "You opened a terminal, so the question went back there")
            }
        }
    }

    /// The agent moved on in this session: anything it was waiting on was answered elsewhere.
    private func settle(session key: String, except: String?) {
        for var t in threads.values where t.sessionKey == key && t.awaitingYou && t.id != except && waiters[t.id] == nil {
            t.resolution = Resolution(kind: .elsewhere, by: .terminal, at: now)
            put(t)
            dropCard(t.id)
        }
    }

    private func hasWaitingThread(session key: String) -> Bool {
        threads.values.contains { $0.sessionKey == key && $0.awaitingYou && (waiters[$0.id] != nil || $0.ask?.kind == .permission) }
    }

    private func latestOpen(agentId: String) -> AgentThread? {
        threads.values.filter { $0.agent.id == agentId && $0.ask == nil && ($0.state == .working || $0.awaitingYou) }
            .max { $0.updatedAt < $1.updatedAt }
    }

    private func touchAgent(_ a: AgentRef, cwd: String?, state: ThreadState, line: String) {
        let at = now
        var s = agents[a.id] ?? AgentStatus(agent: a, cwd: cwd, state: state, line: line, since: at, updatedAt: at, ended: false)
        if s.state != state { s.since = at }
        s.state = state
        s.line = Format.clip(line, 90)
        s.cwd = cwd ?? s.cwd
        s.updatedAt = at
        s.ended = false
        s.agent = a
        agents[a.id] = s
    }

    private func sessionName(_ key: String, cwd: String?) -> String {
        if let n = sessionNames[key] { return n }
        let base = cwd.map(Repo.name) ?? "session"
        let taken = Set(sessionNames.values)
        var name = base
        var letter = UnicodeScalar("B").value
        while taken.contains(name) {
            name = "\(base) · \(Character(UnicodeScalar(letter)!))"
            letter += 1
        }
        sessionNames[key] = name
        return name
    }

    private func ladderAgent(_ t: AgentThread) -> String {
        t.agent.kind == .other ? t.agent.name : t.agent.kind.rawValue
    }

    private func enqueueCard(_ id: String, force: Bool = false) {
        guard force || !isShadow else { return }
        if !cardQueue.contains(id) {
            if threads[id]?.route == .breakthrough { cardQueue.insert(id, at: 0) } else { cardQueue.append(id) }
        }
    }

    private func dropCard(_ id: String) {
        cardQueue.removeAll { $0 == id }
    }

    private func post(_ t: AgentThread, _ text: String) {
        outbox[t.agent.id, default: []].append(AgentMessage(thread: t.id, text: text, at: now))
    }

    private func drain(_ agentId: String) -> [AgentMessage] {
        let m = outbox[agentId] ?? []
        outbox[agentId] = nil
        return m
    }

    private func bumpHits(_ id: String) {
        if let i = rules.firstIndex(where: { $0.id == id }) { rules[i].hits += 1; onConfig?() }
    }

    private func put(_ t: AgentThread) {
        threads[t.id] = t
        onThread?(t)
    }

    private func changed() { onChange?() }

    private func log(_ kind: LogEntry.Kind, _ t: AgentThread?, _ a: AgentRef?, _ text: String) {
        let e = LogEntry(at: now, kind: kind, thread: t?.id, agent: (t?.agent ?? a)?.name, text: text,
                         attention: attention, route: t?.route, shadow: isShadow)
        recentLog.append(e)
        if recentLog.count > 500 { recentLog.removeFirst(recentLog.count - 500) }
        onLog?(e)
    }

    private func shadowVerb(_ r: Route) -> String {
        switch r {
        case .tracked: "track it"
        case .hold: "hold it to the next breakpoint"
        case .askNow: "ask you now"
        case .briefing: "save it for the briefing"
        case .glow: "glow quietly"
        case .breakthrough: "break through"
        case .handled: "handle it"
        }
    }

    private func briefingOrder(_ at: Date) -> (AgentThread, AgentThread) -> Bool {
        { a, b in
            func rank(_ t: AgentThread) -> Int {
                if t.awaitingYou && t.deadline != nil { return 1 }
                if t.awaitingYou { return 0 }
                if t.toConfirm { return 2 }
                if t.route == .handled { return 3 }
                if t.state == .failed { return 4 }
                return 5
            }
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            let wa = a.waited(at: at), wb = b.waited(at: at)
            if wa != wb { return wa > wb }
            return a.updatedAt < b.updatedAt
        }
    }

    // MARK: - Briefing writer

    func composeBriefing(_ items: [AgentThread], offers: [LadderEntry], trigger: Breakpoint, at: Date) -> Briefing {
        var rows: [BriefingItem] = items.map { t in
            let waited = t.waited(at: at)
            if t.awaitingYou, let d = t.deadline {
                let topic = t.topic
                let line = topic.hasPrefix("a ") || topic.hasPrefix("an ")
                    ? "\(t.agent.name) needs \(topic) by \(Format.clock(d))"
                    : "\(t.agent.name) needs you by \(Format.clock(d)): \(topic)"
                return BriefingItem(id: t.id, kind: .deadline, line: line, waited: waited)
            }
            if t.awaitingYou {
                return BriefingItem(id: t.id, kind: .blocked, line: "\(t.agent.name) blocked \(Format.duration(waited)) on \(t.topic)", waited: waited)
            }
            if t.toConfirm {
                return BriefingItem(id: t.id, kind: .guess, line: "\(t.agent.name) went ahead on its guess: \(t.ask?.bestGuess ?? t.topic)", waited: 0)
            }
            if let r = t.resolution, t.route == .handled {
                let how = r.by == .rule ? "by your rule" : "by Kairo"
                let what: String
                switch r.kind {
                case .approved: what = "Approved \(t.topic) for \(t.agent.name) \(how)"
                case .denied: what = "Denied \(t.topic) for \(t.agent.name) \(how)"
                default:
                    let said = "“\(Format.clip(r.text ?? "", 60))”"
                    what = r.by == .rule ? "Your rule answered \(t.agent.name): \(said)" : "Kairo answered \(t.agent.name): \(said)"
                }
                return BriefingItem(id: t.id, kind: .handled, line: what, waited: 0)
            }
            if t.state == .failed {
                return BriefingItem(id: t.id, kind: .failed, line: "\(t.agent.name) failed: \(t.title)", waited: 0)
            }
            return BriefingItem(id: t.id, kind: .finished, line: "\(t.agent.name): \(t.title)", waited: 0)
        }
        for o in offers {
            rows.append(BriefingItem(id: Ladder.key(agent: o.agent, type: o.questionType), kind: .offer,
                                     line: "You sent \(o.unchangedStreak) drafts for “\(o.questionType)” unchanged. Let Kairo answer these itself?",
                                     waited: 0))
        }
        let lead: String
        switch lastBusy {
        case .inMeeting: lead = "While you were in your meeting"
        case .away: lead = "While you were away"
        default: lead = "While you were in flow"
        }
        let sentences = rows.prefix(3).map { $0.line.hasSuffix(".") || $0.line.hasSuffix("?") || $0.line.hasSuffix("”") ? $0.line : $0.line + "." }
        var headline = lead + ": " + sentences.joined(separator: " ")
        if rows.count > 3 { headline += " And \(rows.count - 3) more." }
        return Briefing(id: "b_" + UUID().uuidString.prefix(8).lowercased(), at: at, trigger: trigger, why: trigger.why,
                        lead: lead, headline: headline, items: rows)
    }

    // MARK: - Hook helpers

    /// A one-line question and briefing topic for a tool permission request.
    public static func describe(tool: String, input: [String: Any]) -> (question: String, topic: String, command: String?) {
        func str(_ k: String) -> String? {
            if let s = input[k] as? String, !s.isEmpty { return s }
            if let a = input[k] as? [String], !a.isEmpty { return a.joined(separator: " ") }
            return nil
        }
        switch tool {
        case "Bash", "shell", "exec_command", "local_shell":
            let cmd = str("command") ?? str("cmd") ?? "a command"
            let short = Format.clip(cmd, 70)
            return ("Run `\(short)`?", commandTopic(cmd), cmd)
        case "Edit", "Write", "MultiEdit", "NotebookEdit":
            let path = str("file_path") ?? str("notebook_path") ?? "a file"
            let name = URL(fileURLWithPath: path).lastPathComponent
            return (tool == "Write" ? "Write \(name)?" : "Edit \(name)?", "an edit to \(name)", nil)
        case "apply_patch":
            return ("Apply a patch?", "a patch", str("command") ?? str("patch"))
        case "WebFetch":
            let url = str("url") ?? ""
            let host = URL(string: url)?.host ?? url
            return ("Fetch \(host)?", "a fetch of \(host)", nil)
        case "WebSearch":
            let q = str("query") ?? ""
            return ("Search the web for “\(Format.clip(q, 50))”?", "a web search", nil)
        default:
            if tool.hasPrefix("mcp__") {
                let parts = tool.split(separator: "_", omittingEmptySubsequences: true)
                let server = parts.count > 1 ? String(parts[1]) : "an MCP server"
                let name = parts.count > 2 ? parts[2...].joined(separator: "_") : tool
                return ("Use \(server)’s \(name)?", "\(server)’s \(name)", nil)
            }
            return ("Use \(tool)?", tool, nil)
        }
    }

    /// "a migration" reads better in a briefing than the raw command.
    public static func commandTopic(_ cmd: String) -> String {
        let c = cmd.lowercased()
        let named: [(String, String)] = [
            (#"\bmigrat"#, "a migration"), (#"\bdeploy\b"#, "a deploy"), (#"\b(npm|pnpm|yarn|bun) (i|install|add)\b|\bpip install\b|\bbrew install\b"#, "an install"),
            (#"\bgit push\b"#, "a push"), (#"\bdocker\b"#, "a Docker command"),
        ]
        for (re, name) in named where c.range(of: re, options: .regularExpression) != nil { return name }
        if Safety.category(of: cmd) == .tests { return "a test run" }
        if Safety.category(of: cmd) == .build { return "a build" }
        return "`\(Format.clip(cmd, 40))`"
    }

    /// The question an agent ended its turn on, if it ended on one.
    public static func closingQuestion(_ message: String) -> String? {
        let lines = message.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard var last = lines.last else { return nil }
        last = last.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        let stripped = last.trimmingCharacters(in: CharacterSet(charactersIn: " _*)").union(.whitespaces))
        guard stripped.hasSuffix("?") else { return nil }
        if let r = stripped.range(of: #"[^.!?]*\?$"#, options: .regularExpression) {
            let q = stripped[r].trimmingCharacters(in: .whitespaces)
            if q.count >= 8 { return Format.clip(q, 160) }
        }
        return Format.clip(stripped, 160)
    }
}
