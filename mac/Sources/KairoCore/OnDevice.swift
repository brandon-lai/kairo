import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Drafts with Apple's on-device model: nothing leaves the Mac, no key needed.
/// Used when there's no Anthropic key, and for the one-line "current task".
public enum OnDevice {
    public static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    public static func makeDrafter(rules: @escaping () -> [Rule]) -> Drafter? {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), isAvailable { return OnDeviceDrafter(rules: rules) }
        #endif
        return nil
    }

    /// Reduces visible text to one line like "Writing v2 auth middleware in auth_v2.ts". The input is discarded.
    public static func currentTask(app: String, windowTitle: String?, visibleText: String, completion: @escaping (String?) -> Void) {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), isAvailable {
            Task {
                let session = LanguageModelSession(instructions: """
                You summarize what a person is working on from the text visible in their frontmost window. \
                Reply with one short line in the form of a task, like "Writing the v2 auth middleware in auth_v2.ts". \
                Never include personal data, names of people, or message contents.
                """)
                let prompt = "App: \(app)\nWindow: \(windowTitle ?? "")\nVisible text:\n\(String(visibleText.prefix(3000)))"
                let line = try? await session.respond(to: prompt, generating: TaskLine.self).content.task
                completion(line.map { Format.clip($0.trimmingCharacters(in: CharacterSet(charactersIn: "\" \n")), 90) })
            }
            return
        }
        #endif
        completion(nil)
    }

    /// Model output is checked before use: the small model sometimes adds chat filler.
    public static func clean(_ s: String) -> String? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        for filler in ["Sure! ", "Sure, ", "Certainly! ", "Here's the answer: ", "Here’s the answer: ", "Answer: "] where t.hasPrefix(filler) {
            t = String(t.dropFirst(filler.count))
        }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: "\"“” \n"))
        guard !t.isEmpty, t.count <= 400 else { return nil }
        return t
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct DraftOut {
    @Guide(description: "The reply to send to the agent, in the user's voice, one or two short sentences")
    var answer: String
    @Guide(description: "How sure you are that the user would send this unchanged, from 0 to 1")
    var confidence: Double
    @Guide(description: "Why, in under 12 words")
    var rationale: String
}

@available(macOS 26, *)
@Generable
struct TaskLine {
    @Guide(description: "One line naming the task, under 12 words")
    var task: String
}

@available(macOS 26, *)
final class OnDeviceDrafter: Drafter {
    private let rules: () -> [Rule]
    init(rules: @escaping () -> [Rule]) { self.rules = rules }

    func draft(ask: Ask, agent: AgentRef, cwd: String?, context: WorkContext, history: [String],
               completion: @escaping (Draft?) -> Void) {
        let prompt = AnthropicDrafter.prompt(ask: ask, agent: agent, cwd: cwd, context: context, history: history, rules: rules())
        Task {
            let session = LanguageModelSession(instructions: """
            You draft a reply for the user to a question one of their AI agents asked. Answer as the user would, \
            briefly and concretely. Base it only on the user's current work, rules and past answers given. \
            If they don't support an answer, give your best reply with a confidence under 0.5.
            """)
            guard let out = try? await session.respond(to: prompt, generating: DraftOut.self).content,
                  let text = OnDevice.clean(out.answer) else { return completion(nil) }
            completion(Draft(text: text, confidence: min(1, max(0, out.confidence)), rationale: OnDevice.clean(out.rationale) ?? "From your current work"))
        }
    }
}
#endif
