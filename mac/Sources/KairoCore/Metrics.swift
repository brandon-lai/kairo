import Foundation

/// The PRD's success metrics, computed from the local log. Baselines come from
/// shadow-mode days; there are no targets until there is week-one data.
public struct MetricRow: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var question: String
    public var value: String
    public var baseline: String?
    public var direction: String
}

public enum Metrics {
    public static func compute(log: [LogEntry], threads: [AgentThread], selfChecks: [Date: Bool] = [:],
                               now: Date = Date()) -> [MetricRow] {
        let live = log.filter { !$0.shadow }
        let shadow = log.filter { $0.shadow }
        func days(_ l: [LogEntry]) -> Double {
            guard let first = l.first?.at else { return 1 }
            return max(1, now.timeIntervalSince(first) / 86_400)
        }
        func perDay(_ n: Int, _ l: [LogEntry]) -> String {
            l.isEmpty ? "–" : String(format: "%.1f", Double(n) / days(l))
        }
        func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "–" : "\(Int((Double(a) / Double(b) * 100).rounded()))%" }

        // Interruptions in deep focus: live = what Kairo delivered mid-focus;
        // shadow = every agent event that would have notified you mid-focus.
        let liveInterrupts = live.filter {
            $0.attention == .deepFocus && ($0.kind == .breakthrough || ($0.kind == .routed && ($0.route == .askNow || $0.route == .breakthrough)))
        }.count
        let shadowInterrupts = shadow.filter { $0.kind == .arrived && $0.attention == .deepFocus && $0.thread != nil &&
            !($0.text.hasPrefix(ThreadState.working.label)) }.count

        let resolved = threads.filter { $0.ask != nil && $0.resolution != nil && $0.needsYouSince != nil && $0.resolution?.by != .rule }
        let waits = resolved.map { $0.waited(at: now) }.sorted()
        let median = waits.isEmpty ? nil : waits[waits.count / 2]

        let feedback = log.filter { $0.kind == .feedback }
        let good = feedback.filter { $0.text.hasPrefix(Feedback.goodTiming.label) }.count

        let drafted = threads.filter { $0.draft != nil && $0.resolution?.by == .you && $0.resolution?.kind == .answered }
        let unchanged = drafted.filter { $0.resolution?.edited == false }.count

        let autonomous = threads.filter { $0.resolution?.by == .kairo }.count + log.filter { $0.kind == .undo }.count
        let undone = log.filter { $0.kind == .undo }.count

        let dropped = log.filter { $0.kind == .resolved && $0.text.contains("after the hold limit") }.count +
            threads.filter { $0.awaitingYou && now.timeIntervalSince($0.needsYouSince ?? now) > 86_400 }.count

        let checks = log.filter { $0.kind == .check }
        let lastCheck = selfChecks.max { $0.key < $1.key }

        return [
            MetricRow(id: "interruptions", name: "Interruptions during deep focus per day", question: "Is flow protected",
                      value: perDay(liveInterrupts, live), baseline: shadow.isEmpty ? nil : perDay(shadowInterrupts, shadow),
                      direction: "Down, near zero outside real deadlines"),
            MetricRow(id: "blocked", name: "Agent blocked time per request", question: "Are agents waiting less on you",
                      value: median.map { "\(Format.duration($0)) median" } ?? "–", baseline: nil, direction: "Down"),
            MetricRow(id: "timing", name: "Delivery timing rated good", question: "Is the attention model right",
                      value: pct(good, feedback.count), baseline: nil, direction: "Up"),
            MetricRow(id: "drafts", name: "Drafted answers accepted without edits", question: "Is Kairo ready to answer on its own",
                      value: pct(unchanged, drafted.count), baseline: nil, direction: "Up"),
            MetricRow(id: "undone", name: "Autonomous answers undone", question: "Is autonomy safe",
                      value: autonomous == 0 ? "–" : "\(undone) of \(autonomous)", baseline: nil, direction: "Near zero"),
            MetricRow(id: "dropped", name: "Dropped loops", question: "Does nothing get lost",
                      value: "\(dropped)", baseline: nil, direction: "Zero"),
            MetricRow(id: "checks", name: "Manual checks of terminals", question: "Do you trust it",
                      value: perDay(checks.count, log), baseline: nil, direction: "Down"),
            MetricRow(id: "selfcheck", name: "“I stopped thinking about my other agents”", question: "The real goal",
                      value: lastCheck.map { $0.value ? "Yes" : "Not yet" } ?? "Not asked yet", baseline: nil, direction: "Yes"),
        ]
    }
}
