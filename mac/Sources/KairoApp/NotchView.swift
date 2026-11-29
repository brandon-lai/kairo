import SwiftUI
import KairoCore

struct FrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Fills the transparent panel; the surface hangs from the top edge (or the top-right corner).
struct NotchRoot: View {
    @ObservedObject var model: AppModel
    let size: CGSize

    var body: some View {
        ZStack(alignment: model.geometry.corner ? .topTrailing : .top) {
            Color.clear
            NotchSurfaceView(model: model, surface: model.surface)
                .background(GeometryReader { p in
                    Color.clear.preference(key: FrameKey.self, value: p.frame(in: .named("panel")))
                })
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .coordinateSpace(name: "panel")
        .onPreferenceChange(FrameKey.self) { model.shapeFrame = $0 }
        .environment(\.colorScheme, .dark)
    }
}

struct SurfaceShape: Shape {
    var flare: CGFloat
    var radius: CGFloat
    var pill: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        pill ? PillShape(radius: radius).path(in: r) : NotchShape(flare: flare, bottom: radius).path(in: r)
    }
}

struct NotchSurfaceView: View {
    @ObservedObject var model: AppModel
    let surface: Surface
    @State private var contentHeight: CGFloat = 0

    private var g: NotchGeometry { model.geometry }
    private var wing: CGFloat {
        switch surface {
        case .dot: 44
        case .glow: 14
        default: 0
        }
    }
    private var flare: CGFloat { g.corner ? 0 : (surface.expanded ? 12 : 6) }
    private var collapsedHeight: CGFloat { g.corner ? 26 : g.notchHeight }
    private var width: CGFloat {
        if surface.expanded { return surface.width }
        if g.corner { return surface == .dot ? 92 : 48 }
        return g.notchWidth + 2 * wing + 2 * flare
    }
    private var height: CGFloat { surface.expanded ? max(contentHeight, collapsedHeight + 40) : collapsedHeight }
    private var shape: SurfaceShape {
        SurfaceShape(flare: flare, radius: surface.expanded ? (g.corner ? 18 : 22) : (g.corner ? 13 : 10), pill: g.corner)
    }
    /// The corner pill has nothing to show when the notch would be dark.
    private var drawn: Bool { !(g.corner && (surface == .dark || surface == .silent)) }

    var body: some View {
        shape
            .fill(K.notch)
            .opacity(drawn ? 1 : 0)
            .frame(width: width, height: height)
            .overlay(alignment: .top) {
                ZStack(alignment: .top) {
                    if surface.expanded {
                        ExpandedView(model: model, surface: surface)
                            .padding(.top, g.corner ? 14 : g.notchHeight + 8)
                            .padding(.horizontal, 16 + flare)
                            .padding(.bottom, 16)
                            .frame(width: surface.width)
                            .id(surface.key)
                            .transition(.blurFade)
                    } else {
                        CollapsedView(model: model, surface: surface, wing: wing, flare: flare)
                            .frame(width: width, height: collapsedHeight)
                            .transition(.opacity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { p in Color.clear.preference(key: HeightKey.self, value: p.size.height) })
            }
            .clipShape(shape)
            .onPreferenceChange(HeightKey.self) { contentHeight = $0 }
            .animation(surface.expanded ? K.open : K.close, value: surface)
            .animation(K.open, value: contentHeight)
            .accessibilityElement(children: surface.expanded ? .contain : .ignore)
            .accessibilityLabel(surface.expanded ? "" : collapsedLabel)
    }

    private var collapsedLabel: String {
        let p = model.presentation
        switch surface {
        case .dot: return "Kairo: \(p.held) held for your next break"
        case .glow: return "Kairo: \(p.glowCount) ready when you are"
        default: return "Kairo"
        }
    }
}

enum Compact {
    /// "40s", "12m", "1h", "1h5m": for the narrow wing beside the notch.
    /// Minutes only: a seconds counter ticking beside the notch would pull you out of focus.
    static func wait(_ t: TimeInterval, under: String = "") -> String {
        let s = Int(t.rounded())
        if s < 60 { return under }
        let m = s / 60
        if m < 60 { return "\(m)m" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h\(m % 60)m"
    }
}

struct CollapsedView: View {
    @ObservedObject var model: AppModel
    let surface: Surface
    let wing: CGFloat
    let flare: CGFloat

    var body: some View {
        let p = model.presentation
        let longest = model.desk.heldThreads.map { $0.waited(at: model.desk.now) }.max().map { Compact.wait($0) } ?? ""
        if model.geometry.corner {
            HStack(spacing: 6) {
                if surface == .dot {
                    Circle().fill(K.dot(p.warmth)).frame(width: 7, height: 7)
                    Text("\(p.held)").font(K.digits).foregroundStyle(K.ink)
                    Text(longest).font(K.digits).foregroundStyle(K.dim)
                } else if surface == .glow {
                    Capsule().fill(K.warmth(p.warmth)).frame(width: 20, height: 3)
                }
            }
        } else {
            HStack(spacing: 0) {
                Color.clear.frame(width: flare)
                Text(surface == .dot ? longest : "")
                    .font(K.digits).foregroundStyle(K.dim)
                    .frame(width: wing)
                Color.clear.frame(width: model.geometry.notchWidth)
                HStack(spacing: 5) {
                    if surface == .dot {
                        Circle().fill(K.dot(p.warmth)).frame(width: 7, height: 7)
                        Text("\(p.held)").font(K.digits).foregroundStyle(K.ink).contentTransition(.numericText())
                    }
                }
                .frame(width: wing)
                Color.clear.frame(width: flare)
            }
            .overlay(alignment: .bottom) {
                if surface == .glow {
                    Capsule().fill(K.warmth(max(0.35, p.warmth)))
                        .frame(width: model.geometry.notchWidth * 0.42, height: 2)
                        .padding(.bottom, 4)
                }
            }
        }
    }
}

struct ExpandedView: View {
    @ObservedObject var model: AppModel
    let surface: Surface

    var body: some View {
        switch surface {
        case .card(let id):
            if let t = model.desk.threads[id] {
                CardView(model: model, thread: t, breakthrough: model.presentation.breakthrough)
            }
        case .briefing:
            if let b = model.desk.briefing { BriefingView(model: model, briefing: b) }
        case .board: BoardView(model: model)
        case .held: HeldView(model: model)
        case .glowList: GlowListView(model: model)
        case .openLoops: OpenLoopsView(model: model)
        case .circleBack: CircleBackView(model: model)
        default: EmptyView()
        }
    }
}

// MARK: - Pieces

struct Header: View {
    let title: String
    var trailing: String? = nil
    var trailingColor: Color = K.dim
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(K.title).foregroundStyle(K.ink).lineLimit(1)
            Spacer(minLength: 8)
            if let trailing { Text(trailing).font(K.small).foregroundStyle(trailingColor).lineLimit(1) }
        }
        .padding(.bottom, 4)
        .accessibilityAddTraits(.isHeader)
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(K.rule).frame(height: 1) }
}

/// Rows, with a scroll area once there are more than fit comfortably.
struct Rows<Content: View>: View {
    let count: Int
    @ViewBuilder var content: () -> Content
    var body: some View {
        if count > 5 {
            ScrollView { VStack(alignment: .leading, spacing: 0) { content() } }
                .frame(height: 360)
                .scrollIndicators(.automatic)
        } else {
            VStack(alignment: .leading, spacing: 0) { content() }
        }
    }
}

enum Status {
    static func of(_ t: AgentThread) -> (String, Color) {
        if t.toConfirm { return ("Guessed", K.ink) }
        if let r = t.resolution {
            switch r.kind {
            case .approved: return (r.by == .you ? "Approved" : "Handled", K.green)
            case .denied: return ("Denied", K.dim)
            case .answered: return (r.by == .you ? "Answered" : "Handled", K.green)
            case .proceedOnGuess: return ("Going", K.dim)
            case .confirmed: return ("Confirmed", K.green)
            case .dismissed: return ("Dismissed", K.dim)
            case .elsewhere: return ("Terminal", K.dim)
            case .undone: return ("Undone", K.dim)
            }
        }
        switch t.state {
        case .needsYou: return t.deadline != nil ? ("Deadline", K.amber) : ((t.ask?.blocked ?? true) ? ("Blocked", K.amber) : ("Asks", K.amber))
        case .working: return ("Working", K.dim)
        case .done: return ("Done", K.green)
        case .failed: return ("Failed", K.red)
        }
    }

    static func right(_ t: AgentThread, now: Date) -> (String, Color) {
        if t.awaitingYou {
            if let d = t.deadline { return ("by " + Format.clock(d), K.amber) }
            return (Format.duration(t.waited(at: now)), K.dim)
        }
        // Like a departures board, every row has a time: when it was handled or finished.
        if let r = t.resolution { return (Format.clock(r.at), K.faint) }
        if t.toConfirm { return (Format.clock(t.updatedAt), K.faint) }
        if t.state == .done || t.state == .failed { return (Format.clock(t.updatedAt), K.faint) }
        return ("", K.dim)
    }
}

struct ThreadRow: View {
    @ObservedObject var model: AppModel
    let thread: AgentThread
    var line: String? = nil
    var showActions = true
    @State private var replying = false
    @State private var correcting = false
    @State private var text = ""

    var body: some View {
        let t = thread
        let status = Status.of(t)
        let right = Status.right(t, now: model.desk.now)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Flap(text: status.0, color: status.1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(K.inline(line ?? t.headline))
                        .font(K.body).foregroundStyle(K.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let cmd = t.ask?.command, t.ask?.kind == .permission {
                        Text(cmd).font(K.mono).foregroundStyle(K.dim).lineLimit(1).truncationMode(.middle)
                    } else if line != nil, t.awaitingYou, let q = t.ask?.question {
                        Text(q).font(K.small).foregroundStyle(K.dim).lineLimit(2)
                    } else if line == nil {
                        Text(t.agentLine).font(K.small).foregroundStyle(K.dim).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Text(right.0).font(K.digits).foregroundStyle(right.1).lineLimit(1)
            }
            if showActions && hasActions {
                actions.padding(.leading, 74)
            }
            if replying || correcting {
                ReplyField(placeholder: correcting ? "What should \(t.agent.name) do instead?" : "Reply to \(t.agent.name)",
                           text: $text) {
                    if correcting { model.correct(t.id, text) } else { model.answer(t.id, text) }
                    replying = false
                    correcting = false
                }
                .padding(.leading, 74)
                .onAppear { if text.isEmpty, replying { text = t.draft?.text ?? "" } }
            }
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .contain)
    }

    private var hasActions: Bool {
        let t = thread
        if t.toConfirm { return true }
        if let r = t.resolution { return r.undoable && t.route == .handled }
        return t.awaitingYou && t.ask != nil
    }

    @ViewBuilder private var actions: some View {
        let t = thread
        HStack(spacing: 6) {
            if t.toConfirm {
                Button("Confirm") { model.confirm(t.id) }.buttonStyle(KButton(kind: .primary))
                Button("Correct…") { correcting.toggle(); replying = false }.buttonStyle(KButton())
            } else if t.resolution != nil {
                Button("Undo") { model.undo(t.id) }.buttonStyle(KButton())
            } else if let ask = t.ask {
                switch ask.kind {
                case .permission:
                    if model.desk.canAnswerInPlace(t.id) {
                        Button("Approve") { model.approve(t.id) }.buttonStyle(KButton(kind: .primary))
                        Button("Deny") { model.deny(t.id) }.buttonStyle(KButton())
                    } else {
                        Button("Dismiss") { model.dismiss(t.id) }.buttonStyle(KButton())
                    }
                case .question:
                    ForEach(Array(ask.options.prefix(3).enumerated()), id: \.offset) { i, o in
                        Button(o) { model.answer(t.id, o) }.buttonStyle(KButton(kind: i == 0 ? .primary : .secondary))
                    }
                    if ask.options.isEmpty {
                        Button("Reply…") { replying.toggle(); correcting = false }.buttonStyle(KButton(kind: .primary))
                        if let g = ask.bestGuess {
                            Button("Use its guess") { model.answer(t.id, g) }.buttonStyle(KButton())
                        }
                    }
                case .followUp:
                    if model.desk.canAnswerInPlace(t.id) {
                        Button("Reply…") { replying.toggle() }.buttonStyle(KButton(kind: .primary))
                    }
                    Button("In terminal") { model.inTerminal(t.id) }.buttonStyle(KButton())
                }
                Button("Later") { model.later(t.id) }.buttonStyle(KButton(kind: .quiet))
            }
        }
    }
}

// MARK: - Card: one item, now

struct CardView: View {
    @ObservedObject var model: AppModel
    let thread: AgentThread
    let breakthrough: Bool
    @State private var text = ""

    var body: some View {
        let t = thread
        let status = Status.of(t)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Flap(text: status.0, color: status.1)
                Text(t.agentLine).font(K.bodyStrong).foregroundStyle(K.dim).lineLimit(1)
                Spacer(minLength: 8)
                Text(Status.right(t, now: model.desk.now).0).font(K.digits).foregroundStyle(K.dim)
            }
            Text(K.inline(t.headline))
                .font(K.title).foregroundStyle(K.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let cmd = t.ask?.command, t.ask?.kind == .permission { Well(text: cmd) }
            if !t.why.isEmpty {
                HStack(spacing: 7) {
                    if breakthrough { Circle().fill(K.amber).frame(width: 6, height: 6) }
                    Text(t.why).font(K.small).foregroundStyle(breakthrough ? K.amber : K.dim)
                }
            }
            if t.ask?.destructive == true {
                Text("It deletes, spends or messages someone, so Kairo always leaves it to you.").font(K.small).foregroundStyle(K.dim)
            }
            if let g = t.ask?.bestGuess, t.awaitingYou {
                Text("Its guess: \(g)").font(K.small).foregroundStyle(K.dim).fixedSize(horizontal: false, vertical: true)
            }
            actions.padding(.top, 2)
        }
        .onAppear { prefill() }
        .onChange(of: t.draft?.text) { prefill() }
    }

    private func prefill() {
        if text.isEmpty, let d = thread.draft?.text { text = d }
    }

    @ViewBuilder private var actions: some View {
        let t = thread
        if t.awaitingYou, let ask = t.ask {
            switch ask.kind {
            case .permission:
                HStack(spacing: 6) {
                    if model.desk.canAnswerInPlace(t.id) {
                        Button("Approve") { model.approve(t.id) }.buttonStyle(KButton(kind: .primary))
                        Button("Deny") { model.deny(t.id) }.buttonStyle(KButton())
                    } else {
                        Text("It stopped waiting. Answer in its terminal.").font(K.small).foregroundStyle(K.dim)
                        Button("Dismiss") { model.dismiss(t.id) }.buttonStyle(KButton())
                    }
                    Spacer(minLength: 8)
                    Button("Later") { model.later(t.id) }.buttonStyle(KButton(kind: .quiet))
                    if model.desk.canAnswerInPlace(t.id) {
                        Button("In terminal") { model.inTerminal(t.id) }.buttonStyle(KButton(kind: .quiet))
                    }
                }
            case .question, .followUp:
                VStack(alignment: .leading, spacing: 8) {
                    if !ask.options.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(Array(ask.options.prefix(4).enumerated()), id: \.offset) { i, o in
                                Button(o) { model.answer(t.id, o) }.buttonStyle(KButton(kind: i == 0 ? .primary : .secondary))
                            }
                            Spacer(minLength: 8)
                            Button("Later") { model.later(t.id) }.buttonStyle(KButton(kind: .quiet))
                        }
                    } else if ask.kind == .question || model.desk.canAnswerInPlace(t.id) {
                        if let d = t.draft {
                            Text("Kairo drafted this from your rules and what you're working on. Send it or edit it.")
                                .font(K.small).foregroundStyle(K.dim)
                                .accessibilityLabel("Draft confidence \(Int(d.confidence * 100)) percent")
                        }
                        ReplyField(placeholder: "Reply to \(t.agent.name)", text: $text) { model.answer(t.id, text) }
                        HStack(spacing: 6) {
                            if let g = ask.bestGuess {
                                Button("Use its guess") { model.answer(t.id, g) }.buttonStyle(KButton())
                            }
                            Spacer(minLength: 8)
                            Button("Later") { model.later(t.id) }.buttonStyle(KButton(kind: .quiet))
                            if ask.kind == .followUp {
                                Button("In terminal") { model.inTerminal(t.id) }.buttonStyle(KButton(kind: .quiet))
                            }
                        }
                    } else {
                        HStack {
                            Text("It stopped waiting. Answer in its terminal.").font(K.small).foregroundStyle(K.dim)
                            Spacer()
                            Button("Dismiss") { model.dismiss(t.id) }.buttonStyle(KButton())
                        }
                    }
                }
            }
        } else {
            HStack {
                Spacer()
                Button("Close") { model.closeCard() }.buttonStyle(KButton())
            }
        }
    }
}

// MARK: - Briefing: at a breakpoint

struct BriefingView: View {
    @ObservedObject var model: AppModel
    let briefing: Briefing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Header(title: briefing.lead, trailing: "\(briefing.why) · \(Format.clock(briefing.at))")
            Rows(count: briefing.items.count) {
                ForEach(Array(briefing.items.enumerated()), id: \.element.id) { i, item in
                    if i > 0 { RowDivider() }
                    if item.kind == .offer {
                        OfferRow(model: model, item: item)
                    } else if let t = model.desk.threads[item.id] {
                        ThreadRow(model: model, thread: t, line: item.line)
                    } else {
                        Text(item.line).font(K.body).foregroundStyle(K.ink).padding(.vertical, 9)
                    }
                }
            }
            RowDivider().padding(.bottom, 10)
            HStack(spacing: 4) {
                if let note = model.note {
                    Text(note).font(K.small).foregroundStyle(K.dim).lineLimit(2)
                } else {
                    Text("Timing:").font(K.small).foregroundStyle(K.faint)
                    ForEach(Feedback.allCases, id: \.self) { f in
                        Button(f.label) { model.feedback(f) }.buttonStyle(KButton(kind: .quiet))
                    }
                }
                Spacer(minLength: 8)
                Button("Done") { model.closeBriefing() }.buttonStyle(KButton())
            }
        }
    }
}

struct OfferRow: View {
    @ObservedObject var model: AppModel
    let item: BriefingItem
    @State private var allowed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Flap(text: allowed ? "Allowed" : "Offer", color: allowed ? K.green : K.amber)
                Text(item.line).font(K.body).foregroundStyle(K.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
            }
            if !allowed {
                Button("Let Kairo answer these") { model.promote(item.id); allowed = true }
                    .buttonStyle(KButton(kind: .primary))
                    .padding(.leading, 74)
            }
        }
        .padding(.vertical, 9)
    }
}

// MARK: - Hover peeks

struct BoardView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let desk = model.desk
        let agents = desk.agents.values.filter { !$0.ended }.sorted { $0.updatedAt > $1.updatedAt }
        VStack(alignment: .leading, spacing: 0) {
            Header(title: desk.attention.label + (desk.context.appName.map { " · \($0)" } ?? ""),
                   trailing: model.modeLine, trailingColor: desk.isShadow || desk.isPaused ? K.amber : K.dim)
            if agents.isEmpty {
                Text("No agents have checked in yet. Connect Claude Code or Codex in Settings, or play the demo from the menu bar.")
                    .font(K.small).foregroundStyle(K.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            } else {
                Rows(count: agents.count) {
                    ForEach(Array(agents.prefix(8).enumerated()), id: \.element.id) { i, a in
                        if i > 0 { RowDivider() }
                        AgentRow(agent: a, now: desk.now)
                    }
                }
            }
            RowDivider().padding(.bottom, 10)
            HStack(spacing: 4) {
                Button(desk.openLoops.isEmpty ? "Open loops" : "Open loops (\(desk.openLoops.count))") { model.show(.openLoops) }.buttonStyle(KButton(kind: .quiet))
                Button("Where I left off") { model.show(.circleBack) }.buttonStyle(KButton(kind: .quiet))
                Spacer(minLength: 8)
                Button("Brief me now") { model.briefMe() }.buttonStyle(KButton())
            }
        }
    }
}

struct AgentRow: View {
    let agent: AgentStatus
    let now: Date
    var body: some View {
        let color: Color = switch agent.state {
        case .needsYou: K.amber
        case .done: K.green
        case .failed: K.red
        case .working: K.dim
        }
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Flap(text: agent.state.label, color: color)
            VStack(alignment: .leading, spacing: 3) {
                Text(([agent.agent.name] + [agent.cwd.map { Repo.name(of: $0) }].compactMap { $0 }).joined(separator: " · "))
                    .font(K.bodyStrong).foregroundStyle(K.ink).lineLimit(1)
                Text(agent.line).font(K.small).foregroundStyle(K.dim).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(Compact.wait(now.timeIntervalSince(agent.since), under: "now")).font(K.digits).foregroundStyle(K.dim)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

struct HeldView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        let desk = model.desk
        let held = desk.heldThreads
        VStack(alignment: .leading, spacing: 0) {
            Header(title: held.count == 1 ? "1 held for your next break" : "\(held.count) held for your next break",
                   trailing: held.first.map { "Longest \(Format.duration($0.waited(at: desk.now)))" })
            Rows(count: held.count) {
                ForEach(Array(held.enumerated()), id: \.element.id) { i, t in
                    if i > 0 { RowDivider() }
                    ThreadRow(model: model, thread: t, showActions: false)
                }
            }
            RowDivider().padding(.bottom, 10)
            HStack(spacing: 8) {
                Text("Anything still waiting at \(Int(desk.settings.maxHoldMinutes)) min breaks through.")
                    .font(K.small).foregroundStyle(K.dim)
                Spacer(minLength: 8)
                Button("Show them now") { model.briefMe() }.buttonStyle(KButton(kind: .primary))
            }
        }
    }
}

struct GlowListView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        let glows = model.desk.glowThreads
        VStack(alignment: .leading, spacing: 0) {
            Header(title: "Ready when you are", trailing: glows.count == 1 ? "1 item" : "\(glows.count) items")
            Rows(count: glows.count) {
                ForEach(Array(glows.enumerated()), id: \.element.id) { i, t in
                    if i > 0 { RowDivider() }
                    ThreadRow(model: model, thread: t)
                }
            }
        }
    }
}

struct OpenLoopsView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        let loops = model.desk.openLoops
        VStack(alignment: .leading, spacing: 0) {
            Header(title: "Open loops", trailing: loops.isEmpty ? nil : "\(loops.count) open, longest wait first")
            if loops.isEmpty {
                Text("Nothing open. Tomorrow starts clean.").font(K.body).foregroundStyle(K.dim).padding(.vertical, 10)
            } else {
                Rows(count: loops.count) {
                    ForEach(Array(loops.enumerated()), id: \.element.id) { i, t in
                        if i > 0 { RowDivider() }
                        ThreadRow(model: model, thread: t)
                    }
                }
            }
            RowDivider().padding(.bottom, 10)
            HStack {
                Spacer()
                Button("Close") { model.show(nil) }.buttonStyle(KButton())
            }
        }
    }
}

struct CircleBackView: View {
    @ObservedObject var model: AppModel
    @State private var noting: String?
    @State private var text = ""

    var body: some View {
        let desk = model.desk
        let cards = desk.cards.filter { !$0.closed }.prefix(6)
        VStack(alignment: .leading, spacing: 0) {
            Header(title: "Where you left off", trailing: cards.isEmpty ? nil : "Saved when you switched tasks")
            if cards.isEmpty {
                Text("Kairo saves your place each time you leave a stretch of work: the window, the repo and the last command you ran.")
                    .font(K.small).foregroundStyle(K.dim).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10)
            }
            ForEach(Array(cards.enumerated()), id: \.element.id) { i, c in
                if i > 0 { RowDivider() }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Flap(text: Format.clock(c.at), color: K.dim)
                        VStack(alignment: .leading, spacing: 3) {
                            let title = c.windowTitle ?? c.app
                            Text(title).font(K.body).foregroundStyle(K.ink).lineLimit(2)
                            // Editors already put the repo in the window title; don't say it twice.
                            let repo = c.repo.map { Repo.name(of: $0) }.flatMap { title.contains($0) ? nil : $0 }
                            if let repo { Text(repo).font(K.small).foregroundStyle(K.dim).lineLimit(1) }
                            if let cmd = c.lastCommand {
                                (Text("Last ran ").font(K.small) + Text(cmd).font(K.mono))
                                    .foregroundStyle(K.dim).lineLimit(1)
                            }
                            if let n = c.note, !n.isEmpty { Text("“\(n)”").font(K.small).foregroundStyle(K.ink) }
                        }
                        Spacer(minLength: 8)
                    }
                    if noting == c.id {
                        ReplyField(placeholder: "One line for future you", text: $text) {
                            desk.annotateCard(c.id, note: text)
                            noting = nil
                            text = ""
                        }
                        .padding(.leading, 74)
                    } else {
                        HStack(spacing: 6) {
                            Button("Add a note") { noting = c.id; text = c.note ?? "" }.buttonStyle(KButton())
                            Button("Done with it") { desk.closeLoop(card: c.id) }.buttonStyle(KButton(kind: .quiet))
                        }
                        .padding(.leading, 74)
                    }
                }
                .padding(.vertical, 9)
            }
            RowDivider().padding(.bottom, 10)
            HStack {
                Button("Save where I am") {
                    let ctx = desk.context
                    desk.saveCard(app: ctx.appName ?? "Your work", windowTitle: ctx.windowTitle, repo: ctx.repo)
                }
                .buttonStyle(KButton(kind: .quiet))
                Spacer()
                Button("Close") { model.show(nil) }.buttonStyle(KButton())
            }
        }
    }
}
