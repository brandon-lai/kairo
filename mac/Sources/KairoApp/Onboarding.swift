import AppKit
import EventKit
import KairoCore
import SwiftUI

final class OnboardingWindow {
    private var window: NSWindow?
    let app: AppController

    init(app: AppController) { self.app = app }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 460),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.backgroundColor = NSColor(K.hex(0x0b0f13))
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: OnboardingView(app: app) { [weak self] in self?.close() })
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        UserDefaults.standard.set(true, forKey: "onboarded")
        window?.close()
    }
}

struct OnboardingView: View {
    let app: AppController
    let done: () -> Void
    @State private var step = 0
    @State private var key = ""
    @State private var tick = 0
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3) { i in
                    Capsule().fill(i == step ? K.amber : K.control).frame(width: i == step ? 22 : 8, height: 4)
                }
            }
            .padding(.bottom, 26)
            .accessibilityElement()
            .accessibilityLabel("Step \(step + 1) of 3")

            Group {
                switch step {
                case 0: intro
                case 1: agents
                default: permissions
                }
            }
            .id(step)
            .transition(.blurFade)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            HStack {
                if step > 0 { Button("Back") { go(step - 1) }.buttonStyle(KButton(kind: .quiet)) }
                Spacer()
                if step < 2 {
                    Button(step == 0 ? "Get started" : "Continue") { go(step + 1) }
                        .buttonStyle(KButton(kind: .primary))
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Done") { done() }.buttonStyle(KButton(kind: .secondary))
                    Button("Play the 90-second demo") { done(); app.playDemo() }
                        .buttonStyle(KButton(kind: .primary))
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 44)
        .padding(.bottom, 28)
        .frame(width: 540, height: 460)
        .background(K.hex(0x0b0f13))
        .foregroundStyle(K.ink)
        .environment(\.colorScheme, .dark)
        .id(tick)
    }

    private func go(_ s: Int) {
        withAnimation(K.open) { step = s }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Stay in flow. Kairo has the rest.").font(.system(size: 24, weight: .semibold))
            Text("Kairo lives in your notch and decides when your agents get to talk to you. While you're focused it holds their questions. At your next natural break it shows them all at once, ordered by how long each has waited. A real deadline still gets through.")
                .font(.system(size: 14)).foregroundStyle(K.dim).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 10) {
                Point(flap: "Held", text: "A small dot in the notch means something is waiting. Hover to see it.")
                Point(flap: "Brief", text: "After a commit, a passing test run or a pause, you get one briefing.")
                Point(flap: "Shadow", text: "For the first days Kairo only watches and logs what it would have done. Switch it to live when the log looks right.")
            }
            .padding(.top, 8)
        }
    }

    private var agents: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Connect your agents").font(.system(size: 24, weight: .semibold))
            Text("Kairo adds its hooks to each agent's settings and keeps a backup of the file. Disconnect any time in Settings.")
                .font(.system(size: 14)).foregroundStyle(K.dim).fixedSize(horizontal: false, vertical: true)
            ForEach([AgentKind.claudeCode, .codex], id: \.self) { kind in
                let on = app.isInstalled(kind)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.label).font(K.bodyStrong)
                        Text(on ? "Connected" : "Not connected").font(K.small).foregroundStyle(on ? K.green : K.dim)
                    }
                    Spacer()
                    Button(on ? "Disconnect" : "Connect") {
                        note = app.install(kind, remove: on)
                        tick += 1
                    }
                    .buttonStyle(KButton(kind: on ? .quiet : .secondary))
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(K.well))
            }
            Text(note ?? "Codex asks you to trust new hooks: run /hooks in Codex once and approve Kairo's. Other agents can use the kairo command; see Settings, Agents.")
                .font(K.small).foregroundStyle(K.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What Kairo can see").font(.system(size: 24, weight: .semibold))
            Text("Everything stays on this Mac. Kairo keeps what it works out (your app, your repo, whether you're in a call), not what it saw.")
                .font(.system(size: 14)).foregroundStyle(K.dim).fixedSize(horizontal: false, vertical: true)
            Grant(title: "Window titles", detail: "Which repo you're in, read only in editors and terminals.",
                  granted: Signals.hasAccessibility) { Signals.askForAccessibility(); tick += 1 }
            Grant(title: "Calendar", detail: "So a meeting counts as a meeting before the call starts.",
                  granted: EKEventStore.authorizationStatus(for: .event) == .fullAccess) {
                app.signals.requestCalendar { _ in tick += 1 }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Drafts (optional)").font(K.bodyStrong)
                HStack {
                    SecureField("Anthropic API key", text: $key, prompt: Text("sk-ant-…"))
                        .textFieldStyle(.roundedBorder)
                    Button("Save") { app.setKey(key); key = ""; tick += 1 }
                        .buttonStyle(KButton(kind: .secondary)).disabled(key.isEmpty)
                }
                Text(app.drafterLine).font(K.small).foregroundStyle(K.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct Point: View {
    let flap: String
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Flap(text: flap, color: K.amber)
            Text(text).font(K.body).foregroundStyle(K.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct Grant: View {
    let title: String
    let detail: String
    let granted: Bool
    let run: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(K.bodyStrong)
                Text(detail).font(K.small).foregroundStyle(K.dim)
            }
            Spacer()
            if granted {
                Text("Allowed").font(K.small).foregroundStyle(K.green)
            } else {
                Button("Allow…", action: run).buttonStyle(KButton(kind: .secondary))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(K.well))
    }
}
