import Foundation

public enum WaitCost: String, Codable, Sendable {
    case low
    case high
}

public struct TriageDecision: Equatable, Sendable {
    public var route: Route
    public var why: String
    public var cost: WaitCost
    public var relevant: Bool
}

/// The attention matrix: cost of waiting × your availability.
public enum Triage {
    /// What it costs to leave this thread waiting. Blocked agents, failures and near
    /// deadlines are expensive; finished work and guesses already acted on are cheap.
    public static func cost(_ t: AgentThread, now: Date) -> WaitCost {
        if let d = t.deadline, t.awaitingYou, d.timeIntervalSince(now) < 2 * 3600 { return .high }
        switch t.state {
        case .failed: return .high
        case .needsYou: return (t.ask?.blocked ?? true) ? .high : .low
        case .done, .working: return .low
        }
    }

    public static func decide(_ t: AgentThread, attention: AttentionState, context: WorkContext,
                              settings: KairoSettings, now: Date) -> TriageDecision {
        let cost = cost(t, now: now)
        let relevant = Repo.matches(cwd: t.cwd, context: context)
        func d(_ r: Route, _ why: String) -> TriageDecision { TriageDecision(route: r, why: why, cost: cost, relevant: relevant) }

        if t.state == .working && !t.toConfirm { return d(.tracked, "Working") }

        let deep = attention == .deepFocus || attention == .inMeeting
        let quiet = deep && settings.isQuiet(t.agent)
        let quietWhy = "\(t.agent.name) can't interrupt \(attention == .inMeeting ? "a meeting" : "deep focus") (your setting)"

        // Deadlines always break through, even in a meeting (contents stay hidden there).
        if let deadline = t.deadline, t.awaitingYou {
            let left = deadline.timeIntervalSince(now)
            if left <= settings.breakthroughLead {
                let when = left <= 0 ? "Deadline passed" : "Deadline in \(Format.duration(left))"
                if quiet { return d(.hold, "\(when); \(quietWhy)") }
                return d(.breakthrough, "\(when), at \(Format.clock(deadline))")
            }
        }
        if cost == .high, t.awaitingYou, t.waited(at: now) >= settings.maxHold {
            if quiet { return d(.hold, quietWhy) }
            return d(.breakthrough, "Blocked \(Format.duration(t.waited(at: now))), past your \(Int(settings.maxHoldMinutes)) min max hold")
        }

        switch attention {
        case .inMeeting:
            return cost == .high ? d(.hold, "You're in a meeting") : d(.briefing, "You're in a meeting")
        case .away:
            return cost == .high ? d(.hold, "You're away") : d(.briefing, "You're away")
        case .deepFocus, .lightWork, .betweenTasks:
            break
        }

        // Relevance moves an item right: a question about the repo you're editing is
        // cheap to answer now, even in deep focus.
        let available = attention == .betweenTasks || relevant
        let busy = attention == .deepFocus ? "You're in deep focus" : "You're working"
        let about = t.repoName.map { "It's about \($0), which you're in" } ?? "It's about what you're doing"
        switch (cost, available) {
        case (.high, false): return d(.hold, busy)
        case (.high, true) where quiet: return d(.hold, quietWhy)
        case (.high, true): return d(.askNow, relevant && attention != .betweenTasks ? about : "You're between tasks")
        case (.low, false): return d(.briefing, busy)
        case (.low, true): return d(.glow, relevant && attention != .betweenTasks ? about : "You're between tasks")
        }
    }
}

public enum AutonomyLevel: Int, Codable, Sendable, CaseIterable, Comparable {
    case timing = 1
    case rules = 2
    case drafts = 3
    case autonomous = 4

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    public var label: String {
        switch self {
        case .timing: "Timing only"
        case .rules: "Your rules"
        case .drafts: "Drafts you approve"
        case .autonomous: "Answers on its own"
        }
    }
}

public struct LadderEntry: Codable, Hashable, Sendable {
    public var agent: String
    public var questionType: String
    public var level: AutonomyLevel
    public var unchangedStreak: Int
    public var drafts: Int
    public var accepted: Int
    public var edited: Int
    public var undone: Int
    public var destructive: Bool

    public init(agent: String, questionType: String, destructive: Bool) {
        self.agent = agent
        self.questionType = questionType
        self.level = .drafts
        self.unchangedStreak = 0
        self.drafts = 0
        self.accepted = 0
        self.edited = 0
        self.undone = 0
        self.destructive = destructive
    }
}

/// Per agent and per question type: timing → rules → drafts → autonomous.
/// Promotion to autonomous is offered, never taken: the user taps to allow it.
public struct Ladder: Codable, Hashable, Sendable {
    public var entries: [String: LadderEntry] = [:]
    public init() {}

    public static func key(agent: String, type: String) -> String { agent + "|" + type }

    public func entry(agent: String, type: String) -> LadderEntry? { entries[Self.key(agent: agent, type: type)] }

    public func level(agent: String, type: String, destructive: Bool) -> AutonomyLevel {
        let l = entry(agent: agent, type: type)?.level ?? .drafts
        return destructive ? min(l, .drafts) : l
    }

    /// Records how a draft fared. Returns true when this entry just became eligible for autonomy.
    @discardableResult
    public mutating func record(agent: String, type: String, destructive: Bool, unchanged: Bool, threshold: Int) -> Bool {
        let k = Self.key(agent: agent, type: type)
        var e = entries[k] ?? LadderEntry(agent: agent, questionType: type, destructive: destructive)
        e.destructive = e.destructive || destructive
        e.drafts += 1
        if unchanged {
            e.accepted += 1
            e.unchangedStreak += 1
        } else {
            e.edited += 1
            e.unchangedStreak = 0
        }
        entries[k] = e
        return unchanged && e.unchangedStreak == threshold && !e.destructive && e.level < .autonomous
    }

    public func eligible(threshold: Int) -> [LadderEntry] {
        entries.values.filter { !$0.destructive && $0.level < .autonomous && $0.unchangedStreak >= threshold }
            .sorted { $0.agent < $1.agent }
    }

    public mutating func promote(agent: String, type: String) -> Bool {
        let k = Self.key(agent: agent, type: type)
        guard var e = entries[k], !e.destructive else { return false }
        e.level = .autonomous
        entries[k] = e
        return true
    }

    public mutating func set(agent: String, type: String, level: AutonomyLevel) {
        let k = Self.key(agent: agent, type: type)
        var e = entries[k] ?? LadderEntry(agent: agent, questionType: type, destructive: false)
        e.level = e.destructive ? min(level, .drafts) : level
        entries[k] = e
    }

    /// An autonomous answer the user undid drops the pair back to drafts.
    public mutating func undo(agent: String, type: String) {
        let k = Self.key(agent: agent, type: type)
        var e = entries[k] ?? LadderEntry(agent: agent, questionType: type, destructive: false)
        e.undone += 1
        e.unchangedStreak = 0
        e.level = min(e.level, .drafts)
        entries[k] = e
    }
}
