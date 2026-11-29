import AppKit
import EventKit
import KairoCore
import ServiceManagement
import SwiftUI

final class SettingsWindow {
    private var window: NSWindow?
    let app: AppController

    init(app: AppController) { self.app = app }

    func show(tab: SettingsTab = .general) {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 560),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "Kairo Settings"
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        window?.contentViewController = NSHostingController(rootView: SettingsView(app: app, model: app.model, tab: tab))
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

enum SettingsTab: String, Hashable { case general, agents, rules, privacy, activity }

struct SettingsView: View {
    let app: AppController
    @ObservedObject var model: AppModel
    @State var tab: SettingsTab

    var body: some View {
        TabView(selection: $tab) {
            GeneralTab(app: app, model: model).tabItem { Label("General", systemImage: "gearshape") }.tag(SettingsTab.general)
            AgentsTab(app: app, model: model).tabItem { Label("Agents", systemImage: "terminal") }.tag(SettingsTab.agents)
            RulesTab(model: model).tabItem { Label("Rules", systemImage: "list.bullet.rectangle") }.tag(SettingsTab.rules)
            PrivacyTab(app: app, model: model).tabItem { Label("Privacy", systemImage: "hand.raised") }.tag(SettingsTab.privacy)
            ActivityTab(model: model).tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }.tag(SettingsTab.activity)
        }
        .frame(width: 620, height: 560)
    }
}

private struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - General

private struct GeneralTab: View {
    let app: AppController
    @ObservedObject var model: AppModel
    @State private var loginError: String?

    var body: some View {
        let d = model.desk
        Form {
            Section {
                Picker("Mode", selection: model.setting(\.mode)) {
                    Text("Shadow: watch and log, change nothing").tag(KairoMode.shadow)
                    Text("Live: hold, brief and answer").tag(KairoMode.live)
                }
                Caption("Shadow mode shows what Kairo would have held, when it would have briefed you, and what it would have answered, without touching any agent. Switch to live once the log under Activity looks right.")
                LabeledContent("Pause") {
                    if d.isPaused, let until = d.settings.pausedUntil {
                        Button("Resume (paused until \(Format.clock(until)))") { model.update { $0.pausedUntil = nil } }
                    } else {
                        Button("Pause for an hour") { model.update { $0.pausedUntil = Date().addingTimeInterval(3600) } }
                    }
                }
            }
            Section("Where Kairo lives") {
                Picker("Placement", selection: $model.placement) {
                    ForEach(Placement.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Open Kairo at login", isOn: Binding(get: { SMAppService.mainApp.status == .enabled }, set: setLogin))
                if let loginError { Caption(loginError) }
            }
            Section("Timing") {
                Stepper("Hold an item at most \(Int(d.settings.maxHoldMinutes)) min", value: model.setting(\.maxHoldMinutes), in: 5...90, step: 5)
                Stepper("Break through \(Int(d.settings.breakthroughLeadMinutes)) min before a deadline", value: model.setting(\.breakthroughLeadMinutes), in: 2...30, step: 1)
                Stepper("A \(Int(d.settings.pauseBreakpointSeconds)) s pause counts as a break", value: model.setting(\.pauseBreakpointSeconds), in: 30...300, step: 15)
                Stepper("Deep focus after \(Int(d.settings.deepFocusMinutes)) min in one work app", value: model.setting(\.deepFocusMinutes), in: 3...30, step: 1)
                Stepper("Away after \(Int(d.settings.awaySeconds / 60)) min without input", value: model.setting(\.awaySeconds), in: 120...1800, step: 60)
                Caption("Your Timing taps on each briefing (Good timing, Too soon, Too late) nudge these for you.")
            }
            Section {
                Button("Play the 90-second demo") { app.playDemo() }
                    .disabled(model.demoRunning)
            }
        }
        .formStyle(.grouped)
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "macOS didn't allow that: \(error.localizedDescription). Open at login works from Kairo.app in Applications."
        }
        model.refresh()
    }
}

// MARK: - Agents

private struct AgentsTab: View {
    let app: AppController
    @ObservedObject var model: AppModel
    @State private var result: String?
    @State private var copied: String?

    var body: some View {
        Form {
            Section("Connect") {
                ForEach([AgentKind.claudeCode, .codex], id: \.self) { kind in
                    let on = app.isInstalled(kind)
                    LabeledContent {
                        Button(on ? "Disconnect" : "Connect") { result = app.install(kind, remove: on) }
                    } label: {
                        Text(kind.label)
                        Text(on ? "Hooks installed. New sessions report to Kairo." : "Not connected")
                    }
                }
                if let result { Caption(result) }
                Caption("Connecting adds Kairo's hooks to ~/.claude/settings.json or ~/.codex/hooks.json and keeps a backup of the file. Codex asks you to trust new hooks: run /hooks in Codex once and approve Kairo's.")
            }
            Section("Everything else") {
                CopyRow(label: "Claude Code tools (MCP)", value: Installer.claudeMCPCommand(kairo: Paths.cli), copied: $copied)
                CopyRow(label: "Commits and test runs as breakpoints (add to ~/.zshrc)",
                        value: "eval \"$(\(Installer.quoted(Paths.cli)) shell-init zsh)\"", copied: $copied)
                Caption("Any other agent can use the CLI: kairo report, kairo ask, kairo mark. See the README.")
            }
            Section("Who may break through deep focus") {
                let agents = model.knownAgents
                if agents.isEmpty {
                    Caption("Agents appear here once they've reported to Kairo.")
                }
                ForEach(agents, id: \.id) { a in
                    Toggle(isOn: Binding(get: { !model.desk.settings.isQuiet(a) }, set: { allow in
                        model.update { s in
                            s.quietAgents.removeAll { $0.lowercased() == a.name.lowercased() }
                            if !allow { s.quietAgents.append(a.name) }
                        }
                    })) {
                        Text(a.name)
                        Text("\(a.kind.label). When off, even its deadlines wait for your next break.")
                    }
                }
            }
            Section("Autonomy, per agent and question type") {
                let entries = model.desk.ladder.entries.values.sorted { ($0.agent, $0.questionType) < ($1.agent, $1.questionType) }
                if entries.isEmpty {
                    Caption("Each kind of question starts at drafts you approve. After \(model.desk.settings.autonomyThreshold) drafts accepted unchanged, Kairo offers to answer that kind itself. It never takes the step without your tap, and destructive commands never go past drafts.")
                }
                ForEach(entries, id: \.self) { e in
                    Picker(selection: Binding(get: { e.level }, set: { l in
                        model.desk.setLevel(agent: e.agent, type: e.questionType, level: l)
                        model.refresh()
                    })) {
                        ForEach(AutonomyLevel.allCases, id: \.self) { l in
                            Text(l.label).tag(l).disabled(e.destructive && l == .autonomous)
                        }
                    } label: {
                        Text("\(e.agent): \(e.questionType)")
                        Text("\(e.accepted) of \(e.drafts) drafts accepted unchanged\(e.destructive ? " · destructive, capped at drafts" : "")")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct CopyRow: View {
    let label: String
    let value: String
    @Binding var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
            HStack(alignment: .top) {
                Text(value).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(copied == value ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(value, forType: .string)
                    copied = value
                }
            }
        }
    }
}

// MARK: - Rules

private struct RulesTab: View {
    @ObservedObject var model: AppModel
    @State private var action: RuleAction = .approve
    @State private var agent = ""
    @State private var category: CommandCategory? = .tests
    @State private var pattern = ""
    @State private var answer = ""

    var body: some View {
        Form {
            Section("Your rules") {
                if model.desk.rules.isEmpty {
                    Caption("No rules yet. A rule answers one kind of question the same way every time, and Kairo lists each use in your briefing with undo.")
                }
                ForEach(model.desk.rules) { r in
                    HStack {
                        Toggle(isOn: Binding(get: { r.enabled }, set: { on in
                            var rs = model.desk.rules
                            if let i = rs.firstIndex(where: { $0.id == r.id }) { rs[i].enabled = on }
                            model.desk.setRules(rs)
                            model.refresh()
                        })) {
                            Text(Self.describe(r))
                            Text(r.hits == 1 ? "Used once" : "Used \(r.hits) times")
                        }
                        Button(role: .destructive) {
                            model.desk.removeRule(r.id)
                            model.refresh()
                        } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Delete rule")
                    }
                }
            }
            Section("Add a rule") {
                Picker("Then", selection: $action) {
                    ForEach([RuleAction.approve, .deny, .answer, .proceed, .hold, .brief], id: \.self) { Text($0.label).tag($0) }
                }
                Picker("When the command is", selection: $category) {
                    Text("Anything").tag(CommandCategory?.none)
                    ForEach(CommandCategory.allCases, id: \.self) { Text($0.label).tag(CommandCategory?.some($0)) }
                }
                TextField("And matches (optional)", text: $pattern, prompt: Text("npm run *"))
                TextField("From agent (optional)", text: $agent, prompt: Text("claude-code"))
                if action == .answer {
                    TextField("Answer with", text: $answer, prompt: Text("Use the staging database"))
                }
                Button("Add rule") {
                    let p = pattern.trimmingCharacters(in: .whitespaces)
                    let a = agent.trimmingCharacters(in: .whitespaces)
                    model.desk.addRule(Rule(action: action, answer: action == .answer ? answer : nil,
                                            agent: a.isEmpty ? nil : a, category: category, pattern: p.isEmpty ? nil : p))
                    pattern = ""; answer = ""
                    model.refresh()
                }
                .disabled(action == .answer && answer.trimmingCharacters(in: .whitespaces).isEmpty)
                Caption("Rules never approve a destructive command. Those always come to you.")
            }
        }
        .formStyle(.grouped)
    }

    static func describe(_ r: Rule) -> String {
        var what = r.category?.label ?? "anything"
        if let p = r.pattern { what += " matching “\(p)”" }
        let who = r.agent.map { " from \($0)" } ?? ""
        let then = r.action == .answer ? "Answer “\(r.answer ?? "")”" : r.action.label
        return "\(then): \(what)\(who)"
    }
}

// MARK: - Privacy

private struct PrivacyTab: View {
    let app: AppController
    @ObservedObject var model: AppModel
    @State private var key = ""
    @State private var newExclusion = ""
    @State private var confirmWipe = false
    @State private var tick = 0

    var body: some View {
        let s = model.desk.settings
        Form {
            Section("What Kairo looks at") {
                Toggle(isOn: model.setting(\.readWindowTitles)) {
                    Text("Window titles in editors and terminals")
                    Text("Tells Kairo which repo you're in. Never read in a browser, mail or chat.")
                }
                if s.readWindowTitles && !Signals.hasAccessibility {
                    PermissionRow(text: "Needs Accessibility access.", button: "Allow…") {
                        Signals.askForAccessibility(); tick += 1
                    }
                }
                Toggle(isOn: model.setting(\.calendarEnabled)) {
                    Text("Your calendar")
                    Text("A meeting with people in it counts as a meeting even before the call starts.")
                }
                if s.calendarEnabled && EKEventStore.authorizationStatus(for: .event) != .fullAccess {
                    PermissionRow(text: "Needs calendar access.", button: "Allow…") {
                        app.signals.requestCalendar { _ in tick += 1 }
                    }
                }
                Toggle(isOn: model.setting(\.screenRead)) {
                    Text("Read the front window to name your task")
                    Text(OnDevice.isAvailable
                         ? "Off by default. At most once a minute, text is recognised on this Mac, reduced to one line by the on-device model, then discarded. An eye in the menu bar shows while it reads."
                         : "Needs Apple Intelligence, which isn't available on this Mac.")
                }
                .disabled(!OnDevice.isAvailable)
                if s.screenRead && !ScreenReader.hasPermission {
                    PermissionRow(text: "Needs Screen Recording access.", button: "Allow…") {
                        ScreenReader.askForPermission(); tick += 1
                    }
                }
                Caption("Microphone and camera are checked only for whether they're in use, never recorded. During a call or a shared screen the notch stays empty and is left out of screen captures.")
            }
            Section("Never look at these apps") {
                ForEach(s.excludedBundleIds, id: \.self) { b in
                    HStack {
                        Text(Self.appName(b)).frame(maxWidth: .infinity, alignment: .leading)
                        Button("Remove") { model.update { $0.excludedBundleIds.removeAll { $0 == b } } }
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Bundle ID", text: $newExclusion, prompt: Text("com.example.App"))
                    Button("Add front app") {
                        if let b = app.lastOtherApp { model.update { if !$0.excludedBundleIds.contains(b) { $0.excludedBundleIds.append(b) } } }
                    }
                    Button("Add") {
                        let b = newExclusion.trimmingCharacters(in: .whitespaces)
                        guard !b.isEmpty else { return }
                        model.update { if !$0.excludedBundleIds.contains(b) { $0.excludedBundleIds.append(b) } }
                        newExclusion = ""
                    }
                }
            }
            Section("Drafts") {
                Caption(app.drafterLine)
                HStack {
                    SecureField("Anthropic API key", text: $key, prompt: Text(Keychain.get("anthropic") == nil ? "sk-ant-…" : "Saved in your keychain"))
                    Button("Save") { app.setKey(key); key = "" }.disabled(key.isEmpty)
                    if Keychain.get("anthropic") != nil {
                        Button("Remove") { app.setKey(nil) }
                    }
                }
                Caption("With a key, drafts are written by Claude from the agent's question and the one-line context Kairo keeps. Nothing else leaves this Mac.")
            }
            Section("Your data") {
                LabeledContent("Stored in", value: KairoPaths.home.path)
                Caption("Threads and the activity log are kept for 30 days, then deleted.")
                Button("Delete everything Kairo has stored…", role: .destructive) { confirmWipe = true }
            }
        }
        .formStyle(.grouped)
        .id(tick)
        .confirmationDialog("Delete everything Kairo has stored?", isPresented: $confirmWipe) {
            Button("Delete everything", role: .destructive) { app.wipe() }
        } message: {
            Text("Threads, the activity log, rules, your autonomy ladder and circle-back cards. Your agents' own settings stay as they are.")
        }
    }

    private static let knownNames = [
        "com.apple.MobileSMS": "Messages", "com.apple.mail": "Mail", "com.apple.Health": "Health",
        "net.whatsapp.WhatsApp": "WhatsApp", "com.tinyspeck.slackmacgap": "Slack", "ru.keepcoder.Telegram": "Telegram",
        "com.1password.1password": "1Password", "com.agilebits.onepassword7": "1Password 7",
    ]

    static func appName(_ bundle: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return knownNames[bundle] ?? bundle }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

private struct PermissionRow: View {
    let text: String
    let button: String
    let run: () -> Void

    var body: some View {
        HStack {
            Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
            Spacer()
            Button(button, action: run)
        }
    }
}

// MARK: - Activity

private struct ActivityTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section("Is it working? (last 28 days)") {
                ForEach(model.service.metrics()) { m in
                    LabeledContent {
                        Text(m.value).monospacedDigit()
                    } label: {
                        Text(m.name)
                        Text(m.baseline.map { "\(m.question) Before Kairo: \($0)." } ?? m.question)
                    }
                }
            }
            Section("What Kairo did, or would have done") {
                let log = model.desk.recentLog.suffix(60).reversed()
                if log.isEmpty { Caption("Nothing yet. Connect an agent under Agents, or play the demo.") }
                ForEach(Array(log.enumerated()), id: \.offset) { _, e in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Format.clock(e.at)).monospacedDigit().foregroundStyle(.secondary).frame(width: 58, alignment: .leading)
                        Text((e.shadow ? "Would have: " : "") + e.text).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout)
                }
            }
        }
        .formStyle(.grouped)
    }
}
