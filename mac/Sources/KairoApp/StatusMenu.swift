import AppKit
import KairoCore

/// The menu bar item: a way into everything that isn't the notch, and the screen-read indicator.
final class StatusMenu: NSObject, NSMenuDelegate {
    let model: AppModel
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onSettings: (() -> Void)?
    var onDemo: (() -> Void)?
    var onAttention: ((AttentionState?) -> Void)?
    var attentionOverride: () -> AttentionState? = { nil }

    init(model: AppModel) {
        self.model = model
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        item.button?.imagePosition = .imageLeading
        item.button?.setAccessibilityLabel("Kairo")
        update()
    }

    /// The held count sits next to the icon, so a glance at the menu bar says how much is waiting.
    func update() {
        guard let b = item.button else { return }
        b.image = model.screenReading ? Self.eye : Self.icon
        let held = model.service.isDemo ? 0 : model.desk.heldThreads.count
        b.title = held > 0 ? " \(held)" : ""
        b.toolTip = model.screenReading ? "Kairo is reading the front window, on this Mac" : "Kairo"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let d = model.desk
        info(menu, model.modeLine)
        let attention = attentionOverride().map { "\($0.label) (set by you)" } ?? d.attention.label
        info(menu, "You: \(attention)")
        let live = d.agents.values.filter { !$0.ended }
        info(menu, live.isEmpty ? "No agents connected" : "\(live.count) agent\(live.count == 1 ? "" : "s") running")
        if let p = model.problem { info(menu, p) }
        menu.addItem(.separator())

        let loops = d.openLoops.count
        add(menu, loops == 0 ? "Open loops" : "Open loops (\(loops))", key: "o") { [weak self] in self?.model.show(.openLoops) }
        add(menu, "Where you left off", key: "l") { [weak self] in self?.model.show(.circleBack) }
        add(menu, "Brief me now", key: "b") { [weak self] in self?.model.briefMe() }
        menu.addItem(.separator())

        let shadow = d.settings.mode == .shadow
        let mode = add(menu, shadow ? "Shadow mode: on" : "Shadow mode: off") { [weak self] in
            self?.model.update { $0.mode = shadow ? .live : .shadow }
        }
        mode.state = shadow ? .on : .off
        if d.isPaused {
            add(menu, "Resume") { [weak self] in self?.model.update { $0.pausedUntil = nil } }
        } else {
            add(menu, "Pause for an hour") { [weak self] in
                self?.model.update { $0.pausedUntil = Date().addingTimeInterval(3600) }
            }
        }
        let sub = NSMenu()
        let current = attentionOverride()
        let auto = add(sub, "Automatic") { [weak self] in self?.onAttention?(nil) }
        auto.state = current == nil ? .on : .off
        for s in AttentionState.allCases {
            let i = add(sub, s.label) { [weak self] in self?.onAttention?(s) }
            i.state = current == s ? .on : .off
        }
        let at = NSMenuItem(title: "Attention", action: nil, keyEquivalent: "")
        at.submenu = sub
        menu.addItem(at)
        menu.addItem(.separator())

        add(menu, model.demoRunning ? "Demo running…" : "Play the 90-second demo") { [weak self] in self?.onDemo?() }
            .isEnabled = !model.demoRunning
        add(menu, "Settings…", key: ",") { [weak self] in self?.onSettings?() }
        add(menu, "Quit Kairo", key: "q") { NSApp.terminate(nil) }
    }

    private func info(_ menu: NSMenu, _ text: String) {
        let i = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        i.isEnabled = false
        menu.addItem(i)
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, key: String = "", _ run: @escaping () -> Void) -> NSMenuItem {
        let i = ClosureItem(title: title, key: key, run: run)
        menu.addItem(i)
        return i
    }

    /// The notch, drawn: a rounded tab hanging from a bar, with the warmth dot inside.
    static let icon: NSImage = draw { r in
        NSBezierPath(roundedRect: NSRect(x: 1, y: 12, width: 16, height: 1.6), xRadius: 0.8, yRadius: 0.8).fill()
        let tab = NSBezierPath()
        tab.move(to: NSPoint(x: 3.5, y: 13))
        tab.line(to: NSPoint(x: 3.5, y: 8))
        tab.curve(to: NSPoint(x: 7, y: 4.5), controlPoint1: NSPoint(x: 3.5, y: 6), controlPoint2: NSPoint(x: 5, y: 4.5))
        tab.line(to: NSPoint(x: 11, y: 4.5))
        tab.curve(to: NSPoint(x: 14.5, y: 8), controlPoint1: NSPoint(x: 13, y: 4.5), controlPoint2: NSPoint(x: 14.5, y: 6))
        tab.line(to: NSPoint(x: 14.5, y: 13))
        tab.close()
        tab.lineWidth = 1.4
        tab.stroke()
        NSBezierPath(ovalIn: NSRect(x: 10, y: 7, width: 2.6, height: 2.6)).fill()
        _ = r
    }

    static let eye: NSImage = {
        let i = NSImage(systemSymbolName: "eye", accessibilityDescription: "Reading the screen") ?? icon
        i.isTemplate = true
        return i
    }()

    private static func draw(_ body: @escaping (NSRect) -> Void) -> NSImage {
        let i = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { r in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            body(r)
            return true
        }
        i.isTemplate = true
        i.accessibilityDescription = "Kairo"
        return i
    }
}

final class ClosureItem: NSMenuItem {
    private let run: () -> Void

    init(title: String, key: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { run() }
}
