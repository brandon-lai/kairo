import AppKit
import KairoCore
import SwiftUI

/// `KairoApp --snapshot <dir>`: plays the demo and the day in process, over the same requests agents send,
/// and renders every state the notch passes through to PNG, over a drawn menu bar.
enum Snapshot {
    static let scene = CGSize(width: 1000, height: 560)

    static func run(dir: String, only: String?) {
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let desk = Desk(settings: KairoSettings(), rules: [], ladder: Ladder(), clock: Date.init)
        let service = KairoService(desk: desk, store: nil)
        let model = AppModel(service: service)
        model.placement = .notch
        let notch = NotchGeometry(hasNotch: true, notchWidth: 186, notchHeight: 32, corner: false)
        model.geometry = notch
        service.onChange = { model.refresh() }
        service.onUI = { s in
            switch s {
            case "open_loops": model.show(.openLoops)
            case "circle_back": model.show(.circleBack)
            case "none": model.show(nil)
            default: model.refresh()
            }
        }

        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: scene.width, height: scene.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: SnapshotScene(model: model))
        host.frame = NSRect(origin: .zero, size: scene)
        window.contentView = host
        window.orderFrontRegardless()

        var count = 0
        func shot(_ name: String) {
            model.refresh()
            spin(0.8)
            write(host, to: out.appendingPathComponent(String(format: "%02d-%@.png", count, name)))
            count += 1
            if model.geometry.corner { return }
            // Peeks: what hovering shows in each collapsed state.
            if !model.surface.expanded, model.surface != .silent {
                model.setHovering(true)
                spin(0.8)
                write(host, to: out.appendingPathComponent(String(format: "%02d-%@-hover.png", count, name)))
                count += 1
                model.setHovering(false)
                spin(0.4)
            }
        }

        func play(_ name: String, _ steps: [ScenarioStep], extra: (String, Int) -> Void = { _, _ in }) {
            var step = 0
            var pending: [() -> Void] = []
            let runner = ScenarioRunner(interactive: false, sleep: { _ in }, out: { print($0) }) { req, wait, then in
                if req["type"] as? String == "action" { shot("\(name)\(step)-before-\(req["action"] as? String ?? "action")") }
                var reply: [String: Any]?
                service.handle(req, send: { r in
                    if wait { reply = r } else { pending.append { then?(r) } }
                }, onClose: { _ in })
                guard wait else { return nil }
                let end = Date().addingTimeInterval(3)
                while reply == nil, Date() < end { spin(0.01) }
                pending.forEach { $0() }
                pending.removeAll()
                return reply
            }
            let kept = Array(steps.dropLast())
            for (i, s) in kept.enumerated() {
                step = i
                try? runner.run([s])
                shot("\(name)\(i)-" + slug(s.say))
                extra(name, i)
            }
            try? runner.run([steps.last!])
            model.show(nil)
        }

        if only == nil || only == "demo" {
            play("demo", Scenario.demo())
        }
        if only == nil || only == "day" {
            play("day", Scenario.day()) { _, i in
                // The corner pill, for Macs without a notch: the held dot and the first briefing.
                guard i == 2 || i == 4 else { return }
                model.geometry = NotchGeometry(hasNotch: false, notchWidth: 186, notchHeight: 24, corner: true)
                shot("corner-day\(i)")
                model.geometry = notch
            }
        }
        if only == nil || only == "windows" {
            let app = AppController(service: service)
            render(OnboardingView(app: app, done: {}), size: CGSize(width: 540, height: 460), to: out.appendingPathComponent("onboarding.png"))
            for tab in [SettingsTab.general, .agents, .rules, .privacy, .activity] {
                render(SettingsView(app: app, model: model, tab: tab), size: CGSize(width: 620, height: 560),
                       to: out.appendingPathComponent("settings-\(tab.rawValue).png"))
            }
        }
        print("Wrote \(count) notch captures to \(out.path)")
    }

    static func slug(_ s: String) -> String {
        let words = s.lowercased().split { !$0.isLetter && !$0.isNumber }.prefix(4)
        return words.joined(separator: "-")
    }

    static func spin(_ t: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(t))
    }

    static func write(_ view: NSView, to url: URL) {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    static func render<V: View>(_ v: V, size: CGSize, to url: URL) {
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: v)
        host.frame = NSRect(origin: .zero, size: size)
        w.contentView = host
        w.orderFrontRegardless()
        spin(0.8)
        write(host, to: url)
        w.orderOut(nil)
    }
}

/// A wallpaper, a menu bar with the hardware notch drawn in, and the panel on top.
private struct SnapshotScene: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [K.hex(0x3f464d), K.hex(0x161a1e)], startPoint: .top, endPoint: .bottom)
            MenuBarStrip(corner: model.geometry.corner, held: model.desk.heldThreads.count, now: model.desk.now)
            if !model.geometry.corner {
                // The hardware notch, under the panel, exactly where the real one is.
                NotchShape(flare: 0, bottom: 10).fill(Color.black)
                    .frame(width: model.geometry.notchWidth, height: model.geometry.notchHeight)
            }
            Group {
                if model.geometry.corner {
                    NotchRoot(model: model, size: NotchController.size)
                        .padding(.top, 30).padding(.trailing, 8)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    NotchRoot(model: model, size: NotchController.size)
                }
            }
        }
        .frame(width: Snapshot.scene.width, height: Snapshot.scene.height, alignment: .top)
        .clipped()
    }
}

private struct MenuBarStrip: View {
    let corner: Bool
    let held: Int
    let now: Date

    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: "apple.logo").font(.system(size: 14))
            Text("Cursor").font(.system(size: 13, weight: .bold))
            ForEach(["File", "Edit", "Selection", "View", "Go"], id: \.self) { Text($0).font(.system(size: 13)) }
            Spacer()
            HStack(spacing: 4) {
                Image(nsImage: StatusMenu.icon).renderingMode(.template)
                if held > 0 { Text("\(held)").font(.system(size: 13)) }
            }
            Image(systemName: "wifi").font(.system(size: 13))
            Image(systemName: "battery.75percent").font(.system(size: 15))
            Text("Tue " + Format.clock(now)).font(.system(size: 13))
        }
        .foregroundStyle(Color.white.opacity(0.92))
        .padding(.horizontal, 16)
        .frame(height: corner ? 24 : 32)
        .background(Color.black.opacity(0.35))
    }
}
