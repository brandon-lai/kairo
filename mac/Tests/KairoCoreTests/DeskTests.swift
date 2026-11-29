import XCTest
@testable import KairoCore

final class Clock {
    var now: Date
    init(_ hhmm: String = "09:40") {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        now = Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date())!
    }
    func advance(_ minutes: Double) { now = now.addingTimeInterval(minutes * 60) }
}

/// Lets main-queue work (draft arrivals) run.
func spin(_ seconds: TimeInterval = 0.05) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

func liveDesk(_ clock: Clock, rules: [Rule] = [], answers: Bool = false) -> Desk {
    var s = KairoSettings()
    s.mode = .live
    s.answersEnabled = answers
    return Desk(settings: s, rules: rules, clock: { clock.now })
}

let editor = WorkContext(appName: "Cursor", bundleId: "com.todesktop.230313mzl4w4u92", windowTitle: "auth_v2.ts — api",
                         repo: "~/code/api", task: "Writing the v2 auth middleware")
let sessionB = AgentRef(id: "b", name: "Session B", kind: .claudeCode)
let cowork = AgentRef(id: "cw", name: "Cowork", kind: .cowork)
let instinct = AgentRef(id: "in", name: "Instinct", kind: .messaging)

func permission(_ command: String, session: String = "s1", cwd: String = "~/code/billing") -> [String: Any] {
    ["hook_event_name": "PermissionRequest", "session_id": session, "cwd": cwd, "tool_name": "Bash",
     "tool_input": ["command": command]]
}

final class TriageTests: XCTestCase {
    func thread(_ state: ThreadState, blocked: Bool = true, cwd: String? = nil, deadline: Date? = nil, at: Date) -> AgentThread {
        let ask = state == .needsYou ? Ask(kind: .question, question: "Q?", bestGuess: blocked ? nil : "guess", blocked: blocked) : nil
        return AgentThread(agent: sessionB, title: "T", state: state, cwd: cwd, at: at, deadline: deadline, ask: ask)
    }

    func testTheMatrix() {
        let c = Clock(), s = KairoSettings(), elsewhere = WorkContext(appName: "Cursor", windowTitle: "proration.ts — billing", repo: "~/code/billing")
        func route(_ t: AgentThread, _ a: AttentionState, _ ctx: WorkContext = elsewhere) -> Route {
            Triage.decide(t, attention: a, context: ctx, settings: s, now: c.now).route
        }
        let blocked = thread(.needsYou, cwd: "~/code/api", at: c.now)
        let done = thread(.done, cwd: "~/code/api", at: c.now)
        // High cost × busy → hold; high × available → ask now.
        XCTAssertEqual(route(blocked, .deepFocus), .hold)
        XCTAssertEqual(route(blocked, .betweenTasks), .askNow)
        // Low cost × busy → briefing; low × available → glow.
        XCTAssertEqual(route(done, .deepFocus), .briefing)
        XCTAssertEqual(route(done, .betweenTasks), .glow)
        // Relevance moves right: same repo as the editor.
        XCTAssertEqual(route(blocked, .deepFocus, editor), .askNow)
        XCTAssertEqual(route(done, .deepFocus, editor), .glow)
        // Meetings and away hold or brief, never ask.
        XCTAssertEqual(route(blocked, .inMeeting, editor), .hold)
        XCTAssertEqual(route(done, .away), .briefing)
        // A guess the agent can act on is cheap.
        XCTAssertEqual(Triage.cost(thread(.needsYou, blocked: false, at: c.now), now: c.now), .low)
        XCTAssertEqual(Triage.cost(thread(.failed, at: c.now), now: c.now), .high)
    }

    func testDeadlinesAndMaxHoldBreakThrough() {
        let c = Clock(), s = KairoSettings()
        let soon = thread(.needsYou, deadline: c.now.addingTimeInterval(9 * 60), at: c.now)
        let d = Triage.decide(soon, attention: .inMeeting, context: WorkContext(), settings: s, now: c.now)
        XCTAssertEqual(d.route, .breakthrough)
        XCTAssertTrue(d.why.hasPrefix("Deadline in 9 min"), d.why)

        var old = thread(.needsYou, at: c.now)
        old.needsYouSince = c.now.addingTimeInterval(-26 * 60)
        XCTAssertEqual(Triage.decide(old, attention: .deepFocus, context: WorkContext(), settings: s, now: c.now).route, .breakthrough)
        old.needsYouSince = c.now.addingTimeInterval(-20 * 60)
        XCTAssertEqual(Triage.decide(old, attention: .deepFocus, context: WorkContext(), settings: s, now: c.now).route, .hold)

        // Per-agent permission: a quiet agent waits for the break, even with a deadline.
        var quiet = s
        quiet.quietAgents = [soon.agent.kind.rawValue]
        let held = Triage.decide(soon, attention: .deepFocus, context: WorkContext(), settings: quiet, now: c.now)
        XCTAssertEqual(held.route, .hold)
        XCTAssertTrue(held.why.contains("can't interrupt deep focus"), held.why)
        XCTAssertEqual(Triage.decide(soon, attention: .lightWork, context: WorkContext(), settings: quiet, now: c.now).route, .breakthrough)
    }
}

final class DeskTests: XCTestCase {
    func testHeldPermissionWaitsForTheBreakThenApproves() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: editor)
        var replies: [AgentReply] = []
        let id = desk.hook(source: .claudeCode, payload: permission("npx prisma migrate deploy")) { replies.append($0) }!
        XCTAssertTrue(replies.isEmpty, "a held permission keeps the hook open")
        XCTAssertEqual(desk.presentation.mode, .dot)
        XCTAssertEqual(desk.presentation.held, 1)
        XCTAssertEqual(desk.threads[id]?.topic, "a migration")

        c.advance(19)
        desk.breakpoint(.commit)
        // One item alone comes as a card, not a briefing.
        XCTAssertEqual(desk.presentation.mode, .card)
        desk.approve(id)
        XCTAssertEqual(replies, [.allow])
        XCTAssertEqual(desk.presentation.mode, .dark)
    }

    func testBriefingOrderAndHeadlineMatchThePRD() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: WorkContext(appName: "Cursor", windowTitle: "proration.ts — billing", repo: "~/code/billing"))
        c.advance(12) // 9:52
        desk.hook(source: .claudeCode, payload: permission("npx prisma migrate deploy", session: "b", cwd: "~/code/api")) { _ in }
        c.advance(13) // 10:05
        desk.report(StatusReport(agent: cowork, status: .done, title: "Research draft is ready"))
        let five = Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: c.now)!
        desk.ask(AskRequest(agent: instinct, question: "Book 7:30pm dinner?", topic: "a yes on 7:30pm dinner", deadline: five)) { _ in }
        c.advance(6) // 10:11
        desk.breakpoint(.commit)
        let b = try! XCTUnwrap(desk.briefing)
        XCTAssertEqual(b.items.map(\.kind), [.blocked, .deadline, .finished])
        XCTAssertEqual(b.headline, "While you were in flow: api blocked 19 min on a migration. Instinct needs a yes on 7:30pm dinner by 5pm. Cowork: Research draft is ready.")
        XCTAssertEqual(desk.presentation.mode, .briefing)
    }

    func testClosingABriefingPutsBlockedWorkBackInTheQueue() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: WorkContext())
        let soon = c.now.addingTimeInterval(40 * 60)
        let id = desk.ask(AskRequest(agent: instinct, question: "Book it?", deadline: soon)) { _ in }
        desk.report(StatusReport(agent: cowork, status: .done, title: "Draft ready"))
        desk.breakpoint(.commit)
        desk.closeBriefing()
        XCTAssertEqual(desk.threads[id]?.route, .hold)
        XCTAssertEqual(desk.presentation.held, 1)
        c.advance(31)
        desk.tick()
        XCTAssertEqual(desk.presentation.cardThread, id, "a deadline still breaks through after the briefing closed")
        XCTAssertTrue(desk.presentation.breakthrough)
    }

    func testProceedOnGuessWhenBusyAndConfirmLater() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: editor)
        var reply: AgentReply?
        let id = desk.ask(AskRequest(agent: cowork, question: "Which competitors?", bestGuess: "Linear, Height", blocked: false)) { reply = $0 }
        XCTAssertEqual(reply, .proceedOnGuess)
        XCTAssertEqual(desk.presentation.mode, .dark, "a guess the agent acted on never interrupts")
        XCTAssertEqual(desk.agents[cowork.id]?.state, .working, "an agent going ahead on its guess isn't waiting on you")
        desk.breakpoint(.commit)
        XCTAssertEqual(desk.briefing?.items.first?.kind, .guess)
        desk.correctGuess(id, text: "Add Asana")
        let m = desk.messages(for: cowork.id)
        XCTAssertEqual(m.count, 1)
        XCTAssertTrue(m[0].text.contains("Add Asana"))
    }

    func testADestructiveGuessIsNeverActedOn() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: WorkContext())
        var reply: AgentReply?
        desk.ask(AskRequest(agent: cowork, question: "Drop the users table and reseed?", bestGuess: "Yes", blocked: false)) { reply = $0 }
        XCTAssertEqual(reply, .wait)
    }

    func testRulesApproveTestRunsButNeverDestructiveCommands() {
        let c = Clock()
        let rule = Rule(action: .approve, repo: "billing", category: .tests)
        let desk = liveDesk(c, rules: [rule])
        desk.setAttention(.deepFocus, context: WorkContext())
        var replies: [AgentReply] = []
        desk.hook(source: .claudeCode, payload: permission("npm test -- --watch=false")) { replies.append($0) }
        XCTAssertEqual(replies, [.allow])
        XCTAssertEqual(rule.sentence, "Approve test runs in billing")
        desk.hook(source: .claudeCode, payload: permission("npm test && rm -rf ~/code/billing", session: "s2")) { replies.append($0) }
        XCTAssertEqual(replies.count, 1, "a destructive command is held even when a rule names its category")
        desk.hook(source: .claudeCode, payload: permission("npm test", session: "s3", cwd: "~/code/web")) { replies.append($0) }
        XCTAssertEqual(replies.count, 1, "the rule is scoped to its repo")
        XCTAssertEqual(desk.rules.first?.hits, 1)
    }

    func testANewRuleAppliesToWhatIsAlreadyWaiting() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: WorkContext())
        var replies: [AgentReply] = []
        desk.hook(source: .claudeCode, payload: permission("pytest -q")) { replies.append($0) }
        XCTAssertTrue(replies.isEmpty)
        desk.addRule(Rule(action: .approve, category: .tests))
        XCTAssertEqual(replies, [.allow])
    }

    func testShadowModeChangesNothing() {
        let c = Clock()
        let desk = Desk(settings: KairoSettings(), clock: { c.now })
        XCTAssertTrue(desk.isShadow)
        desk.setAttention(.deepFocus, context: WorkContext())
        var replies: [AgentReply] = []
        desk.hook(source: .claudeCode, payload: permission("npx prisma migrate deploy")) { replies.append($0) }
        XCTAssertEqual(replies, [.passthrough], "the terminal prompt shows at once")
        XCTAssertEqual(desk.presentation.mode, .dark)
        XCTAssertTrue(desk.recentLog.contains { $0.shadow && $0.text.hasPrefix("Would hold it") })
        // A direct question still reaches you, right away.
        desk.ask(AskRequest(agent: cowork, question: "Which competitors?", bestGuess: "Linear", blocked: false)) { replies.append($0) }
        XCTAssertEqual(replies.last, .wait)
        XCTAssertEqual(desk.cardQueue.count, 1)
    }

    func testKairoAnswersOnlyWhenAllowedAndCanBeUndone() {
        let c = Clock(), desk = liveDesk(c, answers: true)
        desk.drafter = ScriptedDrafter()
        desk.setAttention(.deepFocus, context: editor)
        var reply: AgentReply?
        let q = AskRequest(agent: sessionB, question: "Should /invoices use the v2 auth middleware?", questionType: "architecture", cwd: "~/code/api", waitSeconds: 30)
        // At the default level Kairo drafts and you send it.
        let first = desk.ask(q) { reply = $0 }
        spin()
        XCTAssertNil(reply)
        XCTAssertNotNil(desk.threads[first]?.draft)
        XCTAssertEqual(desk.presentation.cardThread, first)
        desk.answer(first, text: desk.threads[first]!.draft!.text)
        if case .answer(_, let by)? = reply { XCTAssertEqual(by, .you) } else { XCTFail("\(String(describing: reply))") }

        // Allowed to answer: it answers and the notch stays dark.
        desk.setLevel(agent: "claude-code", type: "architecture", level: .autonomous)
        reply = nil
        let second = desk.ask(q) { reply = $0 }
        spin()
        if case .answer(let text, let by)? = reply { XCTAssertEqual(by, .kairo); XCTAssertTrue(text.hasPrefix("Yes")) } else { XCTFail("\(String(describing: reply))") }
        XCTAssertEqual(desk.presentation.mode, .dark)
        desk.undo(second)
        XCTAssertEqual(desk.ladder.level(agent: "claude-code", type: "architecture", destructive: false), .drafts)
        XCTAssertTrue(desk.messages(for: sessionB.id).contains { $0.text.contains("withdrew") })
    }

    func testAutonomyIsOfferedAfterTenUnchangedDraftsAndNeverForDestructive() {
        var l = Ladder()
        for i in 1...10 {
            let became = l.record(agent: "codex", type: "naming", destructive: false, unchanged: true, threshold: 10)
            XCTAssertEqual(became, i == 10)
        }
        XCTAssertEqual(l.eligible(threshold: 10).count, 1)
        XCTAssertEqual(l.level(agent: "codex", type: "naming", destructive: false), .drafts, "offered, not taken")
        XCTAssertTrue(l.promote(agent: "codex", type: "naming"))
        XCTAssertEqual(l.level(agent: "codex", type: "naming", destructive: false), .autonomous)
        XCTAssertEqual(l.level(agent: "codex", type: "naming", destructive: true), .drafts)
        for _ in 1...12 { l.record(agent: "codex", type: "deploys", destructive: true, unchanged: true, threshold: 10) }
        XCTAssertFalse(l.promote(agent: "codex", type: "deploys"))
    }

    func testMeetingsStaySilentAndBriefAtTheEnd() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.inMeeting, context: WorkContext(appName: "zoom.us", bundleId: "us.zoom.xos"))
        desk.hook(source: .claudeCode, payload: permission("npx prisma migrate deploy")) { _ in }
        desk.report(StatusReport(agent: cowork, status: .done, title: "Draft ready"))
        desk.breakpoint(.commit)
        XCTAssertNil(desk.briefing, "nothing opens mid-meeting")
        XCTAssertTrue(desk.presentation.hidden)
        desk.setAttention(.betweenTasks, context: WorkContext())
        desk.breakpoint(.meetingEnded)
        XCTAssertEqual(desk.briefing?.lead, "While you were in your meeting")
    }

    func testFollowUpsGoBackToTheTerminalWhenYouOpenOne() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: WorkContext())
        var replies: [AgentReply] = []
        let id = desk.hook(source: .claudeCode, payload: ["hook_event_name": "Stop", "session_id": "s", "cwd": "~/code/web",
                                                         "last_assistant_message": "Done with the refactor.\n\nWant me to also update the docs?"]) { replies.append($0) }!
        XCTAssertEqual(desk.threads[id]?.ask?.question, "Want me to also update the docs?")
        XCTAssertTrue(replies.isEmpty)
        desk.setAttention(.lightWork, context: WorkContext(appName: "Ghostty", bundleId: "com.mitchellh.ghostty"))
        XCTAssertEqual(replies, [.passthrough])
        XCTAssertTrue(desk.recentLog.contains { $0.kind == .check })
    }

    func testFeedbackTunesTiming() {
        let c = Clock(), desk = liveDesk(c)
        desk.feedback(.tooEarly)
        XCTAssertEqual(desk.settings.pauseBreakpointSeconds, 105)
        desk.feedback(.shouldHaveToldMe)
        XCTAssertEqual(desk.settings.maxHoldMinutes, 22)
    }

    func testPeerClosedMeansAnsweredInTheTerminal() {
        let c = Clock(), desk = liveDesk(c)
        desk.setAttention(.deepFocus, context: WorkContext())
        let id = desk.hook(source: .codex, payload: permission("cargo publish")) { _ in }!
        desk.peerClosed(thread: id)
        XCTAssertEqual(desk.threads[id]?.resolution?.by, .terminal)
        XCTAssertEqual(desk.presentation.mode, .dark)
    }

    func testAttentionEngineFindsDeepFocusAndBreakpoints() {
        var s = KairoSettings()
        s.deepFocusMinutes = 8
        let e = AttentionEngine(settings: s)
        let t0 = Date()
        func sample(_ min: Double, _ bundle: String, idle: TimeInterval = 1, call: Bool = false) -> [Breakpoint] {
            e.update(AttentionSample(now: t0.addingTimeInterval(min * 60), bundleId: bundle, appName: bundle, idleSeconds: idle,
                                     inCall: call, calendarMeeting: false, presenting: false))
        }
        _ = sample(0, "com.microsoft.VSCode")
        _ = sample(5, "com.microsoft.VSCode")
        XCTAssertEqual(e.state, .lightWork)
        _ = sample(9, "com.microsoft.VSCode")
        XCTAssertEqual(e.state, .deepFocus)
        XCTAssertEqual(sample(10, "company.thebrowser.Browser"), [.appSwitch])
        XCTAssertEqual(e.state, .betweenTasks)
        _ = sample(15, "us.zoom.xos", call: true)
        XCTAssertEqual(e.state, .inMeeting)
        XCTAssertEqual(sample(40, "company.thebrowser.Browser"), [.meetingEnded])
    }
}
