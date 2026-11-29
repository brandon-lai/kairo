import Foundation

public enum AgentKind: String, Codable, Sendable, CaseIterable {
    case claudeCode = "claude-code"
    case codex
    case cowork
    case messaging
    case other

    public var label: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .cowork: "Cowork"
        case .messaging: "Messaging"
        case .other: "Agent"
        }
    }

    /// Agents that run in a terminal against a repository.
    public var isCoding: Bool { self == .claudeCode || self == .codex }
}

public struct AgentRef: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var kind: AgentKind

    public init(id: String, name: String, kind: AgentKind = .other) {
        self.id = id
        self.name = name
        self.kind = kind
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Agent"
        self.name = name
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? name.lowercased()
        let raw = try c.decodeIfPresent(String.self, forKey: .kind) ?? "other"
        self.kind = AgentKind(rawValue: raw) ?? .other
    }
}

/// Every event Kairo sees becomes a thread with one of these states (PRD principle 2).
public enum ThreadState: String, Codable, Sendable, CaseIterable {
    case working
    case needsYou = "needs_you"
    case done
    case failed

    public var label: String {
        switch self {
        case .working: "Working"
        case .needsYou: "Needs you"
        case .done: "Done"
        case .failed: "Failed"
        }
    }
}

public enum AttentionState: String, Codable, Sendable, CaseIterable {
    case deepFocus = "deep_focus"
    case lightWork = "light_work"
    case betweenTasks = "between_tasks"
    case inMeeting = "in_meeting"
    case away

    public var label: String {
        switch self {
        case .deepFocus: "Deep focus"
        case .lightWork: "Light work"
        case .betweenTasks: "Between tasks"
        case .inMeeting: "In a meeting"
        case .away: "Away"
        }
    }
}

/// Where a thread goes once triaged. The four middle cases are the attention matrix.
public enum Route: String, Codable, Sendable {
    /// Working updates: on the board, never delivered.
    case tracked
    /// High cost, you're busy: quiet amber dot, released at the next breakpoint.
    case hold
    /// High cost, you're between tasks: the notch expands and asks.
    case askNow = "ask_now"
    /// Low cost, you're busy: lands in the next briefing. No dot, no sound.
    case briefing
    /// Low cost, you're between tasks: quiet glow, opens only on hover.
    case glow
    /// A deadline or the max hold time: the only thing that interrupts deep focus.
    case breakthrough
    /// Resolved by a rule or an answer; reported in the briefing.
    case handled

    public var label: String {
        switch self {
        case .tracked: "Tracked"
        case .hold: "Held for the next break"
        case .askNow: "Asked now"
        case .briefing: "Saved for the briefing"
        case .glow: "Glow"
        case .breakthrough: "Broke through"
        case .handled: "Handled"
        }
    }
}

public enum AskKind: String, Codable, Sendable {
    /// A tool permission prompt (approve or deny).
    case permission
    /// A free-form question (answer, proceed on guess, or wait).
    case question
    /// The agent stopped and asked something in its last message.
    case followUp = "follow_up"
}

public struct Ask: Codable, Hashable, Sendable {
    public var kind: AskKind
    public var question: String
    public var bestGuess: String?
    public var blocked: Bool
    public var options: [String]
    /// Groups similar questions for rules and the autonomy ladder, e.g. `permission:Bash:tests`.
    public var questionType: String
    public var tool: String?
    public var command: String?
    public var destructive: Bool

    public init(kind: AskKind, question: String, bestGuess: String? = nil, blocked: Bool = true,
                options: [String] = [], questionType: String = "question", tool: String? = nil,
                command: String? = nil, destructive: Bool = false) {
        self.kind = kind
        self.question = question
        self.bestGuess = bestGuess
        self.blocked = blocked
        self.options = options
        self.questionType = questionType
        self.tool = tool
        self.command = command
        self.destructive = destructive
    }
}

public enum ResolvedBy: String, Codable, Sendable {
    case you
    case rule
    case kairo
    case agent
    case terminal
}

public struct Resolution: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case approved
        case denied
        case answered
        case proceedOnGuess = "proceed_on_guess"
        case confirmed
        case dismissed
        case elsewhere
        case undone
    }

    public var kind: Kind
    public var text: String?
    public var by: ResolvedBy
    public var ruleId: String?
    public var at: Date
    public var edited: Bool

    public init(kind: Kind, text: String? = nil, by: ResolvedBy, ruleId: String? = nil, at: Date, edited: Bool = false) {
        self.kind = kind
        self.text = text
        self.by = by
        self.ruleId = ruleId
        self.at = at
        self.edited = edited
    }

    public var undoable: Bool { kind == .answered && (by == .kairo || by == .rule) }
}

public struct Draft: Codable, Hashable, Sendable {
    public var text: String
    public var confidence: Double
    public var rationale: String
    public init(text: String, confidence: Double, rationale: String) {
        self.text = text
        self.confidence = confidence
        self.rationale = rationale
    }
}

public struct AgentThread: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var agent: AgentRef
    public var title: String
    /// Short phrase used in briefings: "a migration", "`npm test`".
    public var topic: String
    public var detail: String?
    public var state: ThreadState
    public var cwd: String?
    public var sessionKey: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var needsYouSince: Date?
    public var deadline: Date?
    public var ask: Ask?
    public var route: Route
    /// Why it was held, or why it is reaching you now.
    public var why: String
    public var attentionAtArrival: AttentionState?
    public var resolution: Resolution?
    public var draft: Draft?
    public var deliveredAt: Date?
    public var briefedAt: Date?
    /// The agent went ahead on its own guess; confirm at the next breakpoint.
    public var toConfirm: Bool

    public init(id: String = Self.newId(), agent: AgentRef, title: String, topic: String? = nil, detail: String? = nil,
                state: ThreadState, cwd: String? = nil, sessionKey: String? = nil, at: Date, deadline: Date? = nil,
                ask: Ask? = nil) {
        self.id = id
        self.agent = agent
        self.title = title
        self.topic = topic ?? title
        self.detail = detail
        self.state = state
        self.cwd = cwd
        self.sessionKey = sessionKey
        self.createdAt = at
        self.updatedAt = at
        self.needsYouSince = state == .needsYou ? at : nil
        self.deadline = deadline
        self.ask = ask
        self.route = .tracked
        self.why = ""
        self.resolution = nil
        self.draft = nil
        self.deliveredAt = nil
        self.briefedAt = nil
        self.toConfirm = false
    }

    public static func newId() -> String {
        let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
        return "t_" + String((0..<10).map { _ in alphabet.randomElement()! })
    }

    public var isOpen: Bool {
        switch state {
        case .needsYou: resolution == nil
        case .working: toConfirm
        case .done, .failed: deliveredAt == nil && briefedAt == nil && resolution == nil
        }
    }

    public var awaitingYou: Bool { state == .needsYou && resolution == nil }

    public func waited(at now: Date) -> TimeInterval {
        guard let since = needsYouSince else { return 0 }
        let end = resolution?.at ?? now
        return max(0, end.timeIntervalSince(since))
    }

    public var repoName: String? {
        guard let cwd, !cwd.isEmpty else { return nil }
        return URL(fileURLWithPath: Repo.root(of: cwd) ?? cwd).lastPathComponent
    }
}

/// What Kairo knows about the moment, reduced to derived state. Never pixels.
public struct WorkContext: Codable, Hashable, Sendable {
    public var appName: String?
    public var bundleId: String?
    public var windowTitle: String?
    /// Absolute path of the repository being edited, when it can be inferred.
    public var repo: String?
    /// One line describing the current task.
    public var task: String?

    public init(appName: String? = nil, bundleId: String? = nil, windowTitle: String? = nil, repo: String? = nil, task: String? = nil) {
        self.appName = appName
        self.bundleId = bundleId
        self.windowTitle = windowTitle
        self.repo = repo
        self.task = task
    }
}

public enum Breakpoint: String, Codable, Sendable, CaseIterable {
    case commit
    case testsPassed = "tests_passed"
    case appSwitch = "app_switch"
    case inputPause = "input_pause"
    case meetingEnded = "meeting_ended"
    case returned
    case manual

    public var why: String {
        switch self {
        case .commit: "You just committed"
        case .testsPassed: "Your tests passed"
        case .appSwitch: "You switched tasks"
        case .inputPause: "You paused"
        case .meetingEnded: "Your meeting ended"
        case .returned: "You're back"
        case .manual: "You asked for it"
        }
    }
}

public enum KairoMode: String, Codable, Sendable, CaseIterable {
    /// Phase 0: log what Kairo would hold, release and answer, and change nothing.
    case shadow
    /// Phase 1: hold and release for real.
    case live

    public var label: String { self == .shadow ? "Shadow" : "Live" }
}

public struct KairoSettings: Codable, Hashable, Sendable {
    public var mode: KairoMode = .shadow
    public var maxHoldMinutes: Double = 25
    public var breakthroughLeadMinutes: Double = 10
    public var pauseBreakpointSeconds: Double = 90
    public var awaySeconds: Double = 300
    public var deepFocusMinutes: Double = 8
    public var betweenTasksSeconds: Double = 120
    public var autonomyThreshold: Int = 10
    public var answersEnabled: Bool = false
    public var readWindowTitles: Bool = true
    public var calendarEnabled: Bool = true
    /// Opt-in: an on-device read of the front window, reduced to one line ("current task") and discarded.
    public var screenRead: Bool = false
    public var excludedBundleIds: [String] = KairoSettings.defaultExclusions
    public var pausedUntil: Date?
    /// Agents (kind like `messaging`, or a name) that may never interrupt deep focus or a meeting,
    /// not even for a deadline. Their items wait for the next break.
    public var quietAgents: [String] = []

    public init() {}

    public func isQuiet(_ a: AgentRef) -> Bool {
        quietAgents.contains { q in
            let q = q.lowercased()
            return a.kind.rawValue == q || a.name.lowercased() == q || a.id.lowercased() == q
        }
    }

    public static let defaultExclusions = [
        "com.apple.MobileSMS", "com.apple.mail", "com.apple.Health", "net.whatsapp.WhatsApp",
        "com.tinyspeck.slackmacgap", "ru.keepcoder.Telegram", "com.1password.1password", "com.agilebits.onepassword7",
    ]

    public var maxHold: TimeInterval { maxHoldMinutes * 60 }
    public var breakthroughLead: TimeInterval { breakthroughLeadMinutes * 60 }

    public init(from decoder: Decoder) throws {
        let d = KairoSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decodeIfPresent(KairoMode.self, forKey: .mode) ?? d.mode
        maxHoldMinutes = try c.decodeIfPresent(Double.self, forKey: .maxHoldMinutes) ?? d.maxHoldMinutes
        breakthroughLeadMinutes = try c.decodeIfPresent(Double.self, forKey: .breakthroughLeadMinutes) ?? d.breakthroughLeadMinutes
        pauseBreakpointSeconds = try c.decodeIfPresent(Double.self, forKey: .pauseBreakpointSeconds) ?? d.pauseBreakpointSeconds
        awaySeconds = try c.decodeIfPresent(Double.self, forKey: .awaySeconds) ?? d.awaySeconds
        deepFocusMinutes = try c.decodeIfPresent(Double.self, forKey: .deepFocusMinutes) ?? d.deepFocusMinutes
        betweenTasksSeconds = try c.decodeIfPresent(Double.self, forKey: .betweenTasksSeconds) ?? d.betweenTasksSeconds
        autonomyThreshold = try c.decodeIfPresent(Int.self, forKey: .autonomyThreshold) ?? d.autonomyThreshold
        answersEnabled = try c.decodeIfPresent(Bool.self, forKey: .answersEnabled) ?? d.answersEnabled
        readWindowTitles = try c.decodeIfPresent(Bool.self, forKey: .readWindowTitles) ?? d.readWindowTitles
        calendarEnabled = try c.decodeIfPresent(Bool.self, forKey: .calendarEnabled) ?? d.calendarEnabled
        screenRead = try c.decodeIfPresent(Bool.self, forKey: .screenRead) ?? d.screenRead
        excludedBundleIds = try c.decodeIfPresent([String].self, forKey: .excludedBundleIds) ?? d.excludedBundleIds
        pausedUntil = try c.decodeIfPresent(Date.self, forKey: .pausedUntil)
        quietAgents = try c.decodeIfPresent([String].self, forKey: .quietAgents) ?? []
    }
}

/// A note the agent receives on its next call: a correction, a confirmation, an undo.
public struct AgentMessage: Codable, Hashable, Sendable {
    public var thread: String
    public var text: String
    public var at: Date
    public init(thread: String, text: String, at: Date) {
        self.thread = thread
        self.text = text
        self.at = at
    }
}

public struct CircleBackCard: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var at: Date
    public var app: String
    public var windowTitle: String?
    public var repo: String?
    public var lastCommand: String?
    public var note: String?
    public var closed: Bool

    public init(id: String = "c_" + UUID().uuidString.prefix(8).lowercased(), at: Date, app: String, windowTitle: String?,
                repo: String?, lastCommand: String?, note: String? = nil) {
        self.id = id
        self.at = at
        self.app = app
        self.windowTitle = windowTitle
        self.repo = repo
        self.lastCommand = lastCommand
        self.note = note
        self.closed = false
    }

    public var line: String {
        var parts: [String] = []
        if let windowTitle, !windowTitle.isEmpty { parts.append(windowTitle) } else { parts.append(app) }
        if let lastCommand { parts.append("last ran `\(lastCommand)`") }
        if let note, !note.isEmpty { parts.append("“\(note)”") }
        return parts.joined(separator: " · ")
    }
}
