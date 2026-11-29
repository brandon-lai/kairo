import AppKit
import Combine
import KairoCore

/// Owns the service and wires it to the notch, the menu bar, the attention signals and the windows.
final class AppController: NSObject, NSApplicationDelegate {
    let service: KairoService
    let model: AppModel
    let signals: Signals
    private var notch: NotchController?
    private var menu: StatusMenu?
    private lazy var settings = SettingsWindow(app: self)
    private lazy var onboarding = OnboardingWindow(app: self)
    private var subscriptions = Set<AnyCancellable>()
    /// The last app in front that wasn't Kairo, for "Add front app" in Privacy.
    private(set) var lastOtherApp: String?

    init(service: KairoService) {
        self.service = service
        model = AppModel(service: service)
        signals = Signals(model: model)
        super.init()
    }

    static func live() -> AppController {
        try? KairoPaths.ensureHome()
        let store = try? Store(url: KairoPaths.database)
        store?.prune(olderThan: 30)
        let desk = KairoService.load(store: store)
        let c = AppController(service: KairoService(desk: desk, store: store))
        if store == nil { c.model.problem = "Kairo couldn't open its database in \(KairoPaths.home.path). Nothing will be kept after you quit." }
        return c
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        service.makeDrafter = { [weak self] d in self?.makeDrafter(d) }
        service.desk.drafter = makeDrafter(service.desk)
        do {
            try service.start()
        } catch {
            model.problem = "Another Kairo is answering agents (kairo serve?). Quit it, then reopen Kairo."
        }
        service.startTicking()

        service.onChange = { [weak self] in
            guard let self else { return }
            if model.demoRunning != service.isDemo { model.demoRunning = service.isDemo }
            model.refresh()
            menu?.update()
        }
        service.onUI = { [weak self] what in
            guard let self else { return }
            switch what {
            case "open_loops": model.show(.openLoops)
            case "circle_back": model.show(.circleBack)
            case "none": model.show(nil)
            case "settings": settings.show()
            default: model.refresh()
            }
        }
        service.onShowBriefing = { [weak self] in self?.model.refresh() }
        service.onBreakpoint = { [weak self] _ in self?.signals.noteBreakpoint() }
        service.onAttentionOverride = { [weak self] s in self?.signals.override = s }

        notch = NotchController(model: model)
        let m = StatusMenu(model: model)
        m.onSettings = { [weak self] in self?.settings.show() }
        m.onDemo = { [weak self] in self?.playDemo() }
        m.onAttention = { [weak self] s in self?.signals.override = s }
        m.attentionOverride = { [weak self] in self?.signals.override }
        menu = m
        model.$screenReading.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.menu?.update() }
        }.store(in: &subscriptions)

        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let b = app?.bundleIdentifier, b != Bundle.main.bundleIdentifier { self?.lastOtherApp = b }
        }

        refreshHooks()
        signals.start()
        model.refresh()
        if !UserDefaults.standard.bool(forKey: "onboarded") { onboarding.show() }
    }

    func applicationWillTerminate(_ note: Notification) {
        service.persistConfig()
        service.stop()
    }

    // MARK: - Drafts

    func makeDrafter(_ desk: Desk) -> Drafter? {
        let rules: () -> [Rule] = { [weak desk] in desk?.rules ?? [] }
        if let key = Keychain.get("anthropic") { return AnthropicDrafter(key: key, rules: rules) }
        return OnDevice.makeDrafter(rules: rules)
    }

    var drafterLine: String {
        if Keychain.get("anthropic") != nil { return "Drafts are written by Claude with your Anthropic key." }
        if OnDevice.isAvailable { return "Drafts are written on this Mac by Apple's on-device model. Add an Anthropic key for stronger drafts." }
        return "No drafting model on this Mac. Kairo still holds, times and briefs; you answer each question yourself. Add an Anthropic key to get drafts."
    }

    func setKey(_ key: String?) {
        let k = key?.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.set("anthropic", k?.isEmpty == false ? k : nil)
        if !service.isDemo { service.desk.drafter = makeDrafter(service.desk) }
        model.flash(k?.isEmpty == false ? "Key saved to your keychain." : "Key removed.")
        model.refresh()
    }

    // MARK: - Agents

    private var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    func isInstalled(_ kind: AgentKind) -> Bool { Installer.isInstalled(kind, home: home) }

    /// Returns a line saying what changed, or what went wrong.
    func install(_ kind: AgentKind, remove: Bool) -> String {
        do {
            let plans = try Installer.plans(for: kind, home: home, kairo: Paths.cli, remove: remove)
            for p in plans where p.changed { try Installer.apply(p) }
            model.refresh()
            let files = plans.filter(\.changed).map { $0.file.path.replacingOccurrences(of: home.path, with: "~") }
            if files.isEmpty { return remove ? "\(kind.label) wasn't connected." : "\(kind.label) was already connected." }
            return (remove ? "Removed Kairo from " : "Updated ") + files.joined(separator: " and ") + " (backup kept next to it)."
        } catch {
            return "Couldn't update \(kind.label)'s settings: \(error)"
        }
    }

    /// When Kairo.app moves, the hooks still point at the old path. Rewrite them for agents already connected.
    private func refreshHooks() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        for kind in [AgentKind.claudeCode, .codex] where isInstalled(kind) {
            guard let plans = try? Installer.plans(for: kind, home: home, kairo: Paths.cli, remove: false) else { continue }
            for p in plans where p.changed { try? Installer.apply(p) }
        }
    }

    // MARK: - Demo and data

    /// The demo is played by the kairo command in Terminal, so you see each step narrated beside the notch.
    func playDemo() {
        let cli = Paths.cli
        guard FileManager.default.isExecutableFile(atPath: cli) else {
            model.flash("Couldn't find the kairo command next to Kairo.")
            return
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Kairo demo.command")
        let script = "#!/bin/sh\nclear\n\(Installer.quoted(cli)) demo\necho\necho \"You can close this window.\"\n"
        do {
            try script.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
            NSWorkspace.shared.open(file)
        } catch {
            model.flash("Couldn't start the demo: \(error.localizedDescription)")
        }
    }

    func wipe() {
        service.store?.wipe()
        UserDefaults.standard.removeObject(forKey: "onboarded")
        // The desk in memory still holds everything; start over from the empty store.
        let path = Bundle.main.bundlePath
        if Bundle.main.bundleURL.pathExtension == "app" {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", "sleep 1; open \"$0\"", path]
            try? p.run()
        }
        service.stop()
        exit(0)
    }
}

let app = NSApplication.shared
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot") {
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    let dir = i + 1 < args.count ? args[i + 1] : "/tmp/kairo-snapshots"
    let only = args.firstIndex(of: "--only").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    Snapshot.run(dir: dir, only: only)
    exit(0)
}

let controller = AppController.live()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
