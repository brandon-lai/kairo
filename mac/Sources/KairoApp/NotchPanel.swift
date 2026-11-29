import AppKit
import SwiftUI
import KairoCore

/// A borderless panel above the menu bar that never activates Kairo or takes focus from your editor.
/// It only becomes key when you click into a reply field.
final class NotchPanel: NSPanel {
    init(size: CGSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Clicks land on the first try even though the panel is never the active app's key window.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class NotchController {
    static let size = CGSize(width: 680, height: 620)

    let model: AppModel
    let panel: NotchPanel
    private var monitors: [Any] = []
    private var timer: Timer?
    private var wantHover = false
    private var hoverWork: DispatchWorkItem?

    init(model: AppModel) {
        self.model = model
        panel = NotchPanel(size: Self.size)
        let host = FirstMouseHostingView(rootView: NotchRoot(model: model, size: Self.size))
        host.frame = NSRect(origin: .zero, size: Self.size)
        panel.contentView = host

        model.onPlacement = { [weak self] in self?.layout() }
        model.onSurface = { [weak self] s in self?.surfaceChanged(s) }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.layout() }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] _ in self?.track() }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] e in self?.track(); return e }) {
            monitors.append(l)
        }
        // The shape also changes size under a still pointer.
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.track() }
        layout()
        panel.orderFrontRegardless()
    }

    /// The display with the menu bar.
    static var screen: NSScreen? { NSScreen.screens.first }

    static func geometry(for screen: NSScreen, placement: Placement) -> (NotchGeometry, centerX: CGFloat) {
        let hasNotch = screen.safeAreaInsets.top > 0
        let corner = placement == .corner || (placement == .auto && !hasNotch)
        let menuBar = max(24, screen.frame.maxY - screen.visibleFrame.maxY)
        var g = NotchGeometry(hasNotch: hasNotch, notchWidth: 190, notchHeight: menuBar, corner: corner)
        var center = screen.frame.midX
        if hasNotch, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            g.notchWidth = max(120, screen.frame.width - l.width - r.width)
            g.notchHeight = screen.safeAreaInsets.top
            center = screen.frame.minX + l.width + g.notchWidth / 2
        }
        return (g, center)
    }

    func layout() {
        guard let screen = Self.screen else { return }
        let (g, center) = Self.geometry(for: screen, placement: model.placement)
        model.geometry = g
        let s = Self.size
        let origin = g.corner
            ? CGPoint(x: screen.visibleFrame.maxX - s.width - 8, y: screen.visibleFrame.maxY - s.height - 6)
            : CGPoint(x: (center - s.width / 2).rounded(), y: screen.frame.maxY - s.height)
        panel.setFrame(NSRect(origin: origin, size: s), display: true)
        model.refresh()
    }

    private func surfaceChanged(_ s: Surface) {
        // During a call or a shared screen the panel is left out of captures as well as emptied.
        panel.sharingType = model.desk.attention == .inMeeting ? .none : .readOnly
        track()
    }

    /// Mouse events pass through everywhere except the visible shape.
    private func track() {
        let f = model.shapeFrame
        guard f.width > 0 else { return }
        let rect = NSRect(x: panel.frame.minX + f.minX, y: panel.frame.maxY - f.maxY, width: f.width, height: f.height)
        let inside = rect.insetBy(dx: -3, dy: -3).contains(NSEvent.mouseLocation)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        setHover(inside)
    }

    private func setHover(_ on: Bool) {
        guard on != wantHover else { return }
        wantHover = on
        hoverWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.model.setHovering(on) }
        hoverWork = w
        // A short intent delay, so crossing the notch on the way to the menu bar doesn't open it.
        DispatchQueue.main.asyncAfter(deadline: .now() + (on ? 0.22 : 0.35), execute: w)
    }
}
