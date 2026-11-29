import Foundation

/// Canned drafts for `kairo demo`, so the demo answers the same way every time.
/// Real drafts come from the on-device model or Claude.
public final class ScriptedDrafter: Drafter {
    public struct Line {
        public var match: String
        public var draft: Draft
    }

    public let lines: [Line]
    public init(_ lines: [Line] = ScriptedDrafter.demoLines) { self.lines = lines }

    public static let demoLines: [Line] = [
        Line(match: "v2 auth middleware", draft: Draft(
            text: "Yes. Use the v2 middleware in api/middleware/auth_v2.ts; v1 is being retired.",
            confidence: 0.93, rationale: "You're writing auth_v2.ts right now")),
    ]

    public func draft(ask: Ask, agent: AgentRef, cwd: String?, context: WorkContext, history: [String],
                      completion: @escaping (Draft?) -> Void) {
        let q = ask.question.lowercased()
        completion(lines.first { q.contains($0.match.lowercased()) }?.draft)
    }
}

public struct ScenarioStep {
    /// Real seconds to wait before this step, when run interactively.
    public var pause: TimeInterval
    /// "09:52": move the demo clock here first.
    public var clock: String?
    public var say: String
    public var run: (ScenarioRunner) throws -> String?

    public init(pause: TimeInterval = 0, clock: String? = nil, say: String, run: @escaping (ScenarioRunner) throws -> String? = { _ in nil }) {
        self.pause = pause
        self.clock = clock
        self.say = say
        self.run = run
    }
}

/// Plays a scenario against a running Kairo over the same requests agents send.
public final class ScenarioRunner {
    /// `wait: false` sends without waiting for the reply (a hook that stays open), and the
    /// reply, when it comes, goes to the `then` callback.
    public typealias Send = (_ req: [String: Any], _ wait: Bool, _ then: (([String: Any]) -> Void)?) throws -> [String: Any]?

    private let sendImpl: Send
    private let sleep: (TimeInterval) -> Void
    public let out: (String) -> Void
    /// Interactive runs pause between steps and wait for you to tap; tests don't.
    public let interactive: Bool
    public var ids: [String: String] = [:]
    private var clockBase: (demo: Date, real: Date)?
    private let calendar: Calendar

    public init(interactive: Bool, calendar: Calendar = .current, sleep: @escaping (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) },
                out: @escaping (String) -> Void, send: @escaping Send) {
        self.interactive = interactive
        self.calendar = calendar
        self.sleep = sleep
        self.out = out
        self.sendImpl = send
    }

    public var now: Date {
        guard let c = clockBase else { return Date() }
        return c.demo.addingTimeInterval(Date().timeIntervalSince(c.real))
    }

    /// Today at "HH:mm" local time.
    public func at(_ hhmm: String) -> Date {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        return calendar.date(bySettingHour: p.first ?? 9, minute: p.count > 1 ? p[1] : 0, second: 0, of: Date()) ?? Date()
    }

    @discardableResult
    public func send(_ req: [String: Any]) throws -> [String: Any] {
        let r = try sendImpl(req, true, nil) ?? [:]
        if r["ok"] as? Bool == false { throw SocketError.io(r["error"] as? String ?? "Request failed") }
        return r
    }

    public func sendOpen(_ req: [String: Any], then: @escaping ([String: Any]) -> Void) throws {
        _ = try sendImpl(req, false, then)
    }

    public func wait(_ seconds: TimeInterval) { if interactive { sleep(seconds) } }

    public func setClock(_ hhmm: String) throws {
        let d = at(hhmm)
        try send(["type": "demo", "op": "set_clock", "at": KairoJSON.iso.string(from: d)])
        clockBase = (d, Date())
    }

    public func status() throws -> [String: Any] { try send(["type": "status"]) }

    public func run(_ steps: [ScenarioStep]) throws {
        for step in steps {
            if step.pause > 0 { wait(step.pause) }
            if let c = step.clock { try setClock(c) }
            out("\(Format.clock(now).padding(toLength: 8, withPad: " ", startingAt: 0))\(step.say)")
            if let extra = try step.run(self) { out("        → " + extra) }
        }
    }

    /// Polls until `done` holds or the time runs out. Returns whether it held.
    @discardableResult
    public func until(_ seconds: TimeInterval, _ done: ([String: Any]) -> Bool) throws -> Bool {
        let end = Date().addingTimeInterval(interactive ? seconds : 0)
        repeat {
            if done(try status()) { return true }
            if Date() >= end { return false }
            sleep(0.5)
        } while true
    }
}

public enum Scenario {
    static let editor = ["app_name": "Cursor", "bundle_id": "com.todesktop.230313mzl4w4u92"]
    static let browser = ["app_name": "Arc", "bundle_id": "company.thebrowser.Browser"]

    static func agent(_ id: String, _ name: String, _ kind: AgentKind) -> [String: Any] {
        ["id": id, "name": name, "kind": kind.rawValue]
    }

    static let sessionA = agent("demo:a", "Session A", .claudeCode)
    static let sessionB = agent("demo:b", "Session B", .claudeCode)
    static let sessionC = agent("demo:c", "Session C", .claudeCode)
    static let cowork = agent("demo:cowork", "Cowork", .cowork)
    static let instinct = agent("demo:instinct", "Instinct", .messaging)

    static func context(_ app: [String: String], title: String, repo: String?, task: String?) -> [String: Any] {
        var c: [String: Any] = app
        c["window_title"] = title
        if let repo { c["repo"] = repo }
        if let task { c["task"] = task }
        return c
    }

    static func report(_ r: ScenarioRunner, _ agent: [String: Any], _ status: ThreadState, _ title: String,
                       topic: String? = nil, cwd: String? = nil) throws {
        var rep: [String: Any] = ["agent": agent, "status": status.rawValue, "title": title]
        if let topic { rep["topic"] = topic }
        if let cwd { rep["cwd"] = cwd }
        try r.send(["type": "report_status", "report": rep])
    }

    static func replyLine(_ name: String, _ reply: [String: Any]) -> String {
        switch reply["reply"] as? String {
        case "answer":
            let by = (reply["source"] as? String).flatMap(ResolvedBy.init).map { $0 == .kairo ? " (from Kairo)" : $0 == .rule ? " (from your rule)" : " (from you)" } ?? ""
            return "\(name) got: “\(reply["answer"] as? String ?? "")”\(by)"
        case "proceed_on_guess": return "\(name) was told to go ahead on its guess"
        default: return "\(name) is waiting"
        }
    }

    /// The PRD's 90-second demo: five agents, deep focus, one answer from Kairo, one guess,
    /// one breakthrough and one briefing at the commit.
    public static func demo() -> [ScenarioStep] {
        let api = "~/code/api"
        return [
            ScenarioStep(say: "Demo desk in the notch. Your real queue is untouched and comes back at the end.") { r in
                let res = try r.send(["type": "demo", "op": "begin", "drafter": "scripted",
                                      "ladder": [["agent": AgentKind.claudeCode.rawValue, "question_type": "architecture"]]])
                return (res["drafter"] as? String).map { "Drafts: \($0 == "ScriptedDrafter" ? "scripted for the demo" : $0)" }
            },
            ScenarioStep(pause: 1, clock: "09:40", say: "You're writing the v2 auth middleware. Deep focus, so the notch stays dark.") { r in
                try r.send(["type": "attention", "state": AttentionState.deepFocus.rawValue,
                            "context": context(editor, title: "auth_v2.ts — api", repo: api, task: "Writing the v2 auth middleware in auth_v2.ts")])
                return nil
            },
            ScenarioStep(pause: 2, say: "Three Claude Code sessions, Cowork and Instinct are working.") { r in
                try report(r, sessionA, .working, "Moving invoice PDFs to the queue", cwd: "~/code/billing")
                try report(r, sessionB, .working, "Adding the /invoices endpoint", cwd: api)
                try report(r, sessionC, .working, "Fixing the flaky checkout tests", cwd: "~/code/web")
                try report(r, cowork, .working, "Researching competitor pricing")
                try report(r, instinct, .working, "Planning tonight")
                return nil
            },
            ScenarioStep(pause: 5, say: "Session B asks whether /invoices should use the v2 auth middleware. You have auth_v2.ts open, and you let Kairo answer B's design questions, so it answers. The notch never lights.") { r in
                let res = try r.send(["type": "ask", "ask": [
                    "agent": sessionB, "question": "Should the new /invoices endpoint use the v2 auth middleware?",
                    "topic": "the auth middleware", "question_type": "architecture", "cwd": api, "blocked": true, "wait_seconds": 8,
                ] as [String: Any]])
                r.ids["b"] = res["thread"] as? String
                try report(r, sessionB, .working, "Wiring v2 auth into /invoices", cwd: api)
                return replyLine("Session B", res)
            },
            ScenarioStep(pause: 7, say: "Cowork asks which competitors to cover. It has a guess and you're busy, so it goes ahead on the guess.") { r in
                let res = try r.send(["type": "ask", "ask": [
                    "agent": cowork, "question": "Which competitors should the pricing research cover?",
                    "best_guess": "Linear, Height and Asana", "blocked": false, "question_type": "research scope",
                    "topic": "the research scope",
                ] as [String: Any]])
                return replyLine("Cowork", res)
            },
            ScenarioStep(pause: 6, say: "Cowork finishes its draft. That can wait for your break.") { r in
                try report(r, cowork, .done, "Competitor pricing draft is ready", topic: "the research draft")
                return nil
            },
            ScenarioStep(pause: 6, say: "Instinct needs a yes on a 7:30pm table that's held for 10 more minutes. That can't wait, so it breaks through.") { r in
                let deadline = r.now.addingTimeInterval(10 * 60)
                let wait: Double = r.interactive ? 25 : 0
                if r.interactive { r.out("        Tap Book it or Not tonight in the notch.") }
                let res = try r.send(["type": "ask", "ask": [
                    "agent": instinct, "question": "Book the 7:30pm table at Nopa for four? The hold expires in 10 minutes.",
                    "topic": "a yes on 7:30pm dinner", "options": ["Book it", "Not tonight"], "question_type": "booking",
                    "blocked": true, "deadline": KairoJSON.iso.string(from: deadline), "wait_seconds": wait,
                ] as [String: Any]])
                let id = res["thread"] as? String ?? ""
                r.ids["instinct"] = id
                if res["reply"] as? String == "answer" { return replyLine("Instinct", res) }
                try r.send(["type": "action", "action": "answer", "thread": id, "text": "Book it"])
                return "No tap, so the demo answered “Book it” for you"
            },
            ScenarioStep(pause: 3, say: "You commit. That's a breakpoint, so Kairo opens one briefing.") { r in
                try r.send(["type": "mark", "after": "git commit -m \"v2 auth middleware\"", "status": 0, "cwd": api])
                let s = try r.status()
                return (s["briefing"] as? [String: Any])?["headline"] as? String ?? "No briefing"
            },
            ScenarioStep(say: "Undo Kairo's answer, confirm the guess, or close the briefing.") { r in
                if r.interactive {
                    let closed = try r.until(45) { $0["briefing"] == nil }
                    if !closed { r.out("        Closing the briefing.") }
                }
                try r.send(["type": "demo", "op": "end"])
                return "Demo over. Your real desk is back."
            },
        ]
    }

    /// The PRD's walkthrough of a day, on a demo clock.
    public static func day() -> [ScenarioStep] {
        let billing = "~/code/billing"
        let api = "~/code/api"
        return [
            ScenarioStep(say: "A day with Kairo, on a demo clock. Your real queue is untouched.") { r in
                try r.send(["type": "demo", "op": "begin", "drafter": "scripted"])
                return nil
            },
            ScenarioStep(pause: 1, clock: "09:40", say: "Deep focus on proration in billing. The notch is dark.") { r in
                try r.send(["type": "attention", "state": AttentionState.deepFocus.rawValue,
                            "context": context(editor, title: "proration.ts — billing", repo: billing, task: "Fixing proration for mid-cycle upgrades")])
                try report(r, cowork, .working, "Researching competitor pricing")
                try report(r, instinct, .working, "Planning tonight")
                return nil
            },
            ScenarioStep(pause: 3, clock: "09:52", say: "The api session wants to run a migration. It's not what you're on, so Kairo holds it: an amber dot.") { r in
                let payload: [String: Any] = [
                    "hook_event_name": "PermissionRequest", "session_id": "demo-api", "cwd": api, "tool_name": "Bash",
                    "tool_input": ["command": "npx prisma migrate deploy", "description": "Apply the users-table migration"],
                ]
                try r.sendOpen(["type": "hook", "source": AgentKind.claudeCode.rawValue, "payload": payload]) { reply in
                    let out = reply["stdout"] as? String ?? ""
                    r.out("        → The api session's hook got: \(out.contains("\"allow\"") ? "allow" : out.isEmpty ? "no decision" : out)")
                }
                return nil
            },
            ScenarioStep(pause: 3, clock: "10:05", say: "Cowork's draft is ready, and Instinct asks about dinner by 5pm. Both wait.") { r in
                try report(r, cowork, .done, "Research draft is ready", topic: "the research draft")
                let res = try r.send(["type": "ask", "ask": [
                    "agent": instinct, "question": "Book 7:30pm dinner at Nopa for four?", "topic": "a yes on 7:30pm dinner",
                    "options": ["Book it", "Not tonight"], "question_type": "booking", "blocked": true,
                    "deadline": KairoJSON.iso.string(from: r.at("17:00")),
                ] as [String: Any]])
                r.ids["instinct"] = res["thread"] as? String
                let s = try r.status()
                let held = (s["presentation"] as? [String: Any])?["held"] as? Int ?? 0
                return "\(held) held"
            },
            ScenarioStep(pause: 3, clock: "10:11", say: "You commit and switch to the browser. That's a break, so the briefing opens.") { r in
                try r.send(["type": "mark", "after": "git commit -am \"Fix proration\"", "status": 0, "cwd": billing])
                try r.send(["type": "attention", "state": AttentionState.betweenTasks.rawValue,
                            "context": context(browser, title: "Linear — Billing", repo: nil, task: nil)])
                let s = try r.status()
                return (s["briefing"] as? [String: Any])?["headline"] as? String ?? "No briefing"
            },
            ScenarioStep(pause: 4, say: "From the notch, you approve the migration and book dinner.") { r in
                let s = try r.status()
                let open = s["open"] as? [[String: Any]] ?? []
                if let m = open.first(where: { ($0["topic"] as? String) == "a migration" }), let id = m["id"] as? String {
                    try r.send(["type": "action", "action": "approve", "thread": id])
                }
                if let id = r.ids["instinct"] {
                    try r.send(["type": "action", "action": "answer", "thread": id, "text": "Book it"])
                }
                r.wait(2)
                try r.send(["type": "action", "action": "close_briefing"])
                return nil
            },
            ScenarioStep(pause: 3, clock: "10:12", say: "Back in the editor, a card says where you left off.") { r in
                try r.send(["type": "attention", "state": AttentionState.lightWork.rawValue,
                            "context": context(editor, title: "proration.ts — billing", repo: billing, task: "Fixing proration for mid-cycle upgrades")])
                try r.send(["type": "action", "action": "save_card", "text": "Halfway through the mid-cycle upgrade case"])
                try r.send(["type": "demo", "op": "ui", "show": "circle_back"])
                return nil
            },
            ScenarioStep(pause: 4, clock: "11:00", say: "A screen-shared meeting. Kairo stays silent and hides what's waiting.") { r in
                try r.send(["type": "demo", "op": "ui", "show": "none"])
                try r.send(["type": "attention", "state": AttentionState.inMeeting.rawValue,
                            "context": context(["app_name": "zoom.us", "bundle_id": "us.zoom.xos"], title: "Zoom Meeting", repo: nil, task: nil)])
                try report(r, sessionC, .failed, "Checkout tests failed on main", cwd: "~/code/web")
                return nil
            },
            ScenarioStep(pause: 4, clock: "11:45", say: "The meeting ends, and so does the wait.") { r in
                try r.send(["type": "attention", "state": AttentionState.betweenTasks.rawValue,
                            "context": context(browser, title: "Calendar", repo: nil, task: nil)])
                try r.send(["type": "breakpoint", "name": Breakpoint.meetingEnded.rawValue])
                let s = try r.status()
                return (s["briefing"] as? [String: Any])?["headline"] as? String ?? "No briefing"
            },
            ScenarioStep(pause: 3, clock: "15:40", say: "Heads down again. Session A goes ahead on a guess.") { r in
                try r.send(["type": "attention", "state": AttentionState.deepFocus.rawValue,
                            "context": context(editor, title: "proration.ts — billing", repo: billing, task: "Fixing proration for mid-cycle upgrades")])
                let res = try r.send(["type": "ask", "ask": [
                    "agent": sessionA, "question": "Keep the old PDF renderer as a fallback?", "best_guess": "Keep it behind a flag for a week",
                    "blocked": false, "question_type": "cleanup", "cwd": "~/code/invoices", "topic": "the old PDF renderer",
                ] as [String: Any]])
                return replyLine("Session A", res)
            },
            ScenarioStep(pause: 3, clock: "18:15", say: "Session C wants a review of the checkout fix. It's held.") { r in
                try r.send(["type": "ask", "ask": [
                    "agent": sessionC, "question": "Can you review the checkout fix before I merge?", "topic": "a review of the checkout fix",
                    "blocked": true, "question_type": "review", "cwd": "~/code/web",
                ] as [String: Any]])
                return nil
            },
            ScenarioStep(pause: 4, clock: "18:30", say: "End of day: the open loops view.") { r in
                try r.send(["type": "action", "action": "close_briefing"])
                try r.send(["type": "demo", "op": "ui", "show": "open_loops"])
                let s = try r.status()
                return "\((s["open"] as? [Any])?.count ?? 0) open loops"
            },
            ScenarioStep(pause: 6, say: "That's the day.") { r in
                try r.send(["type": "demo", "op": "end"])
                return "Your real desk is back."
            },
        ]
    }
}
