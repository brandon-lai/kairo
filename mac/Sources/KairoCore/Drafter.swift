import Foundation

/// The answer tier: drafts replies to agent questions with a frontier model.
/// It sees only derived context (the question, the guess, the rules, past answers,
/// the one-line work state), never the screen. Off unless the user adds a key.
public final class AnthropicDrafter: Drafter {
    public static let defaultModel = "claude-sonnet-5-5"
    public static let hardModel = "claude-opus-5-5"

    private let key: String
    private let model: String
    private let hard: String
    private let rules: () -> [Rule]
    private let session: URLSession

    public init(key: String, model: String = AnthropicDrafter.defaultModel, hardModel: String = AnthropicDrafter.hardModel,
                rules: @escaping () -> [Rule] = { [] }, session: URLSession = .shared) {
        self.key = key
        self.model = model
        self.hard = hardModel
        self.rules = rules
        self.session = session
    }

    static let system = """
    You draft a reply for the user to a question one of their AI agents asked. The user will see your draft and send it \
    with one tap, or edit it. Answer as the user would, briefly and concretely, in the user's voice. Use their rules and \
    past answers to similar questions. If the context doesn't support a confident answer, say so through a low confidence.
    Reply with only a JSON object: {"answer": string, "confidence": number from 0 to 1, "rationale": string under 15 words}.
    """

    public static func prompt(ask: Ask, agent: AgentRef, cwd: String?, context: WorkContext, history: [String], rules: [Rule]) -> String {
        var lines: [String] = []
        lines.append("Agent: \(agent.name) (\(agent.kind.label))")
        if let cwd { lines.append("Repository: \(Repo.name(of: cwd))") }
        lines.append("Question: \(ask.question)")
        if let g = ask.bestGuess { lines.append("Agent's best guess: \(g)") }
        if !ask.options.isEmpty { lines.append("Options: \(ask.options.joined(separator: " / "))") }
        lines.append("Blocked: \(ask.blocked ? "yes" : "no")")
        var state: [String] = []
        if let a = context.appName { state.append(a) }
        if let r = context.repo { state.append("repo \(Repo.name(of: r))") }
        if let t = context.task { state.append(t) }
        if !state.isEmpty { lines.append("User's current work: \(state.joined(separator: ", "))") }
        let relevant = rules.filter { $0.enabled && ($0.action == .answer || $0.action == .proceed) }.map(\.sentence)
        if !relevant.isEmpty { lines.append("User's rules:\n" + relevant.map { "- \($0)" }.joined(separator: "\n")) }
        if !history.isEmpty { lines.append("User's past answers to similar questions:\n" + history.joined(separator: "\n\n")) }
        return lines.joined(separator: "\n")
    }

    public func draft(ask: Ask, agent: AgentRef, cwd: String?, context: WorkContext, history: [String],
                      completion: @escaping (Draft?) -> Void) {
        let useHard = ask.destructive || (ask.bestGuess == nil && ask.blocked)
        let body: [String: Any] = [
            "model": useHard ? hard : model,
            "max_tokens": 400,
            "system": Self.system,
            "messages": [["role": "user", "content": Self.prompt(ask: ask, agent: agent, cwd: cwd, context: context,
                                                                 history: history, rules: rules())]],
        ]
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        session.dataTask(with: req) { data, _, _ in
            completion(data.flatMap(Self.parse))
        }.resume()
    }

    static func parse(_ data: Data) -> Draft? {
        guard let obj = KairoJSON.object(data), let content = obj["content"] as? [[String: Any]] else { return nil }
        let text = content.compactMap { $0["text"] as? String }.joined()
        return parseDraft(text)
    }

    public static func parseDraft(_ text: String) -> Draft? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let obj = KairoJSON.object(Data(text[start...end].utf8)),
              let answer = obj["answer"] as? String, !answer.isEmpty else { return nil }
        let confidence = (obj["confidence"] as? Double) ?? (obj["confidence"] as? Int).map(Double.init) ?? 0.5
        return Draft(text: answer, confidence: min(1, max(0, confidence)), rationale: obj["rationale"] as? String ?? "Drafted from your past answers")
    }
}
