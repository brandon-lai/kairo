import AppKit
import Combine
import SwiftUI
import KairoCore

enum Placement: String, CaseIterable, Identifiable {
    case auto, notch, corner
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: "Notch on a MacBook, corner pill elsewhere"
        case .notch: "Always the notch"
        case .corner: "Always the corner pill"
        }
    }
}

/// What the notch is showing right now.
enum Surface: Equatable {
    case dark, dot, glow, silent
    case card(String)
    case briefing
    /// Hover peeks.
    case board, held, glowList
    /// Opened from the menu or by the demo.
    case openLoops, circleBack

    var expanded: Bool {
        switch self {
        case .dark, .dot, .glow, .silent: false
        default: true
        }
    }

    var key: String {
        switch self {
        case .card(let id): "card:" + id
        default: String(describing: self)
        }
    }

    var width: CGFloat {
        switch self {
        case .card: 470
        case .briefing, .openLoops: 540
        case .board, .glowList, .circleBack: 460
        case .held: 430
        default: 0
        }
    }
}

struct NotchGeometry: Equatable {
    var hasNotch: Bool
    var notchWidth: CGFloat
    var notchHeight: CGFloat
    var corner: Bool

    static let fallback = NotchGeometry(hasNotch: false, notchWidth: 190, notchHeight: 32, corner: false)
}

final class AppModel: ObservableObject {
    let service: KairoService
    var desk: Desk { service.desk }

    @Published private(set) var revision = 0
    @Published private(set) var hovering = false
    @Published var overlay: Surface?
    @Published var geometry = NotchGeometry.fallback
    @Published var note: String?
    @Published var screenReading = false
    @Published var problem: String?
    @Published var demoRunning = false
    @Published var placement: Placement {
        didSet {
            UserDefaults.standard.set(placement.rawValue, forKey: "placement")
            onPlacement?()
        }
    }

    /// The shape's frame in the panel's top-left coordinates, for hit testing.
    var shapeFrame: CGRect = .zero
    var onPlacement: (() -> Void)?
    var onSurface: ((Surface) -> Void)?
    private var lastSurface: Surface = .dark
    private var hoverSurface: Surface?
    private var noteWork: DispatchWorkItem?

    init(service: KairoService) {
        self.service = service
        placement = Placement(rawValue: UserDefaults.standard.string(forKey: "placement") ?? "") ?? .auto
    }

    func refresh() {
        revision &+= 1
        if let o = overlay, !desk.cardQueue.isEmpty || desk.briefing != nil, o == .openLoops || o == .circleBack {
            // A card or briefing takes the notch; the list can be reopened from the menu.
            overlay = nil
        }
        let s = surface
        if s != lastSurface {
            let was = lastSurface
            lastSurface = s
            onSurface?(s)
            // Glow items opened on hover have been seen; set before this so the change can't re-enter.
            if was == .glowList { desk.markGlowSeen() }
        }
    }

    func setHovering(_ on: Bool) {
        guard on != hovering else { return }
        hovering = on
        refresh()
    }

    var presentation: NotchPresentation { desk.presentation }

    var surface: Surface {
        let p = desk.presentation
        if p.hidden || p.mode == .silent { return .silent }
        switch p.mode {
        case .card: if let id = p.cardThread { return .card(id) }
        case .briefing: return .briefing
        default: break
        }
        if let overlay { return overlay }
        switch p.mode {
        case .dot: return hovering ? .held : .dot
        case .glow: return hovering ? .glowList : .glow
        default: return hovering ? .board : .dark
        }
    }

    func show(_ s: Surface?) {
        overlay = s
        refresh()
    }

    func flash(_ text: String) {
        note = text
        noteWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.note = nil }
        noteWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }

    // MARK: - Actions on the active desk (the demo desk while a demo runs)

    func approve(_ id: String) { desk.approve(id) }
    func deny(_ id: String) { desk.deny(id) }
    func answer(_ id: String, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        desk.answer(id, text: t)
    }
    func confirm(_ id: String) { desk.confirmGuess(id) }
    func correct(_ id: String, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        desk.correctGuess(id, text: t)
    }
    func later(_ id: String) { desk.later(id) }
    func inTerminal(_ id: String) { desk.answerInTerminal(id) }
    func dismiss(_ id: String) { desk.dismiss(id) }
    func undo(_ id: String) { desk.undo(id) }
    func closeBriefing() { desk.closeBriefing() }
    func closeCard() { desk.closeCard() }
    func briefMe() { service.breakpoint(.manual) }

    func promote(_ key: String) {
        let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return }
        desk.promote(agent: parts[0], type: parts[1])
        flash("Kairo will answer “\(parts[1])” itself and list each answer in your briefing, with undo.")
    }

    func feedback(_ f: Feedback, thread: String? = nil) {
        flash(desk.feedback(f, thread: thread))
        refresh()
    }

    // MARK: - Settings

    func update(_ change: (inout KairoSettings) -> Void) {
        var s = desk.settings
        change(&s)
        guard s != desk.settings else { return }
        desk.settings = s
        refresh()
    }

    func setting<T>(_ path: WritableKeyPath<KairoSettings, T>) -> Binding<T> {
        Binding(get: { [unowned self] in desk.settings[keyPath: path] },
                set: { [unowned self] v in update { $0[keyPath: path] = v } })
    }

    var modeLine: String {
        if service.isDemo { return "Demo running" }
        if desk.isPaused, let until = desk.settings.pausedUntil { return "Paused until \(Format.clock(until))" }
        return desk.settings.mode == .shadow ? "Shadow mode: watching, changing nothing" : "Live"
    }

    var knownAgents: [AgentRef] {
        var seen = Set<String>()
        var out: [AgentRef] = []
        for a in desk.agents.values.sorted(by: { $0.updatedAt > $1.updatedAt }) where seen.insert(a.agent.id).inserted {
            out.append(a.agent)
        }
        return out
    }
}

/// Read and written on the main thread only; async work hops back before touching it.
extension AppModel: @unchecked Sendable {}

enum Paths {
    /// The bundled CLI (Kairo.app/Contents/Resources/bin/kairo), or the sibling build product in development.
    static var cli: String {
        let bundled = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/bin/kairo")
        if FileManager.default.isExecutableFile(atPath: bundled.path) { return bundled.path }
        let exe = Bundle.main.executableURL?.resolvingSymlinksInPath() ?? URL(fileURLWithPath: CommandLine.arguments[0])
        return exe.deletingLastPathComponent().appendingPathComponent("kairo").path
    }
}
