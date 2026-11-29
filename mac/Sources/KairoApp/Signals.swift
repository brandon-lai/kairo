import AppKit
import ApplicationServices
import AVFoundation
import EventKit
import KairoCore
import ScreenCaptureKit
import Vision

/// Reads the on-device signals every two seconds and on every app switch, and feeds the attention engine.
/// Everything here is reduced to derived state: an app, a window title, a one-line task. No pixels are kept.
final class Signals {
    let model: AppModel
    let engine: AttentionEngine
    /// Set from the menu or `kairo attention <state>`; nil follows the signals.
    var override: AttentionState? {
        didSet { sample() }
    }

    private var service: KairoService { model.service }
    private var timer: Timer?
    private let events = EKEventStore()
    private var meetingCache: (at: Date, value: Bool)?
    private var lastWork: (app: String, title: String?, repo: String?)?
    private var currentTask: (bundle: String, title: String?, task: String)?
    private let cameras = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external],
                                                           mediaType: .video, position: .unspecified)
    private let microphones = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external],
                                                               mediaType: .audio, position: .unspecified)
    private let reader = ScreenReader()

    init(model: AppModel) {
        self.model = model
        engine = AttentionEngine(settings: model.desk.settings)
        model.desk.engineSettingsChanged = { [weak self] s in self?.engine.settings = s }
    }

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] _ in self?.sample() }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.sample() }
        sample()
    }

    func noteBreakpoint() {
        engine.noteBreakpoint(at: Date())
    }

    func sample() {
        // The demo drives its own desk and clock.
        guard !service.isDemo else { return }
        let desk = service.desk
        let s = desk.settings
        let now = Date()
        let front = NSWorkspace.shared.frontmostApplication
        let bundle = front?.bundleIdentifier
        // Kairo's own settings window isn't leaving your work.
        if bundle == Bundle.main.bundleIdentifier, front != nil { return }
        let excluded = bundle.map { s.excludedBundleIds.contains($0) } ?? false
        let name = excluded ? nil : front?.localizedName
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let call = inCall(front: bundle)
        let meeting = s.calendarEnabled && calendarMeeting(now)
        let presenting = Self.presenting(front)

        let breakpoints = engine.update(AttentionSample(now: now, bundleId: bundle, appName: name, idleSeconds: idle,
                                                        inCall: call, calendarMeeting: meeting, presenting: presenting))
        // Window titles are read only in editors, terminals and design tools: where the repo is,
        // and never in a browser or a private app.
        let isWork = WorkApps.isWork(bundle)
        let title = (isWork && !excluded && s.readWindowTitles) ? Self.windowTitle(front) : nil
        var ctx = WorkContext(appName: name, bundleId: bundle, windowTitle: title)
        if let c = currentTask, c.bundle == bundle, c.title == title { ctx.task = c.task }
        ctx.repo = repo(for: ctx)
        let state = override ?? engine.state
        let before = lastWork
        desk.setAttention(state, context: ctx)
        if isWork { lastWork = (name ?? "your editor", title, ctx.repo) }

        for b in breakpoints {
            if b == .appSwitch, let w = before { desk.saveCard(app: w.app, windowTitle: w.title, repo: w.repo) }
            service.breakpoint(b)
        }

        if s.screenRead, isWork, !excluded, state != .inMeeting, let front, OnDevice.isAvailable {
            reader.maybeRead(app: front, title: title, model: model) { [weak self] task in
                guard let self, let task, let b = bundle else { return }
                currentTask = (b, title, task)
            }
        }
    }

    /// The repo an agent is working in, when the focused window title names it.
    private func repo(for ctx: WorkContext) -> String? {
        for a in model.desk.agents.values {
            guard let cwd = a.cwd, Repo.matches(cwd: cwd, context: ctx) else { continue }
            return Repo.root(of: cwd) ?? cwd
        }
        return nil
    }

    private func inCall(front: String?) -> Bool {
        if cameras.devices.contains(where: { $0.isInUseByAnotherApplication }) { return true }
        guard microphones.devices.contains(where: { $0.isInUseByAnotherApplication }) else { return false }
        // A live microphone alone could be dictation; with a call app open, or a browser in front, it's a call.
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if WorkApps.callApps.contains(where: running.contains) { return true }
        let browsers = ["com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "org.mozilla.firefox",
                        "com.microsoft.edgemac", "com.brave.Browser"]
        return front.map(browsers.contains) ?? false
    }

    private func calendarMeeting(_ now: Date) -> Bool {
        if let c = meetingCache, now.timeIntervalSince(c.at) < 60 { return c.value }
        var value = false
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            let p = events.predicateForEvents(withStart: now.addingTimeInterval(-60), end: now.addingTimeInterval(60), calendars: nil)
            value = events.events(matching: p).contains { e in
                !e.isAllDay && e.startDate <= now && e.endDate > now && e.availability != .free
                    && (e.hasAttendees || e.url != nil)
            }
        }
        meetingCache = (now, value)
        return value
    }

    func requestCalendar(_ done: @escaping (Bool) -> Void) {
        events.requestFullAccessToEvents { ok, _ in DispatchQueue.main.async { done(ok) } }
    }

    static func presenting(_ app: NSRunningApplication?) -> Bool {
        guard let app, let b = app.bundleIdentifier, WorkApps.presentationApps.contains(b) else { return false }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let sizes = NSScreen.screens.map { $0.frame.size }
        return list.contains { w in
            guard (w[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return sizes.contains { $0.width == b["Width"] && $0.height == b["Height"] }
        }
    }

    static func windowTitle(_ app: NSRunningApplication?) -> String? {
        guard let app, AXIsProcessTrusted() else { return nil }
        let el = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(el, 0.25)
        var win: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXFocusedWindowAttribute as CFString, &win) == .success, let win else { return nil }
        var title: CFTypeRef?
        // swiftlint:disable:next force_cast
        guard AXUIElementCopyAttributeValue(win as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success,
              let t = title as? String, !t.isEmpty else { return nil }
        return Format.clip(t, 140)
    }

    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    static func askForAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}

/// The opt-in screen read: one capture of the front window at most once a minute, text recognised
/// on device, reduced by the on-device model to one line, and then all of it discarded.
/// Only touched on the main thread; the capture itself runs in a task and hops back.
final class ScreenReader: @unchecked Sendable {
    private var last = Date.distantPast
    private var busy = false

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }
    static func askForPermission() { _ = CGRequestScreenCaptureAccess() }

    func maybeRead(app: NSRunningApplication, title: String?, model: AppModel, done: @escaping (String?) -> Void) {
        guard !busy, Date().timeIntervalSince(last) > 60, Self.hasPermission else { return }
        busy = true
        last = Date()
        model.screenReading = true
        let pid = app.processIdentifier
        let name = app.localizedName ?? "your editor"
        Task {
            let text = await Self.capture(pid: pid)
            OnDevice.currentTask(app: name, windowTitle: title, visibleText: text ?? "") { task in
                DispatchQueue.main.async {
                    self.busy = false
                    model.screenReading = false
                    done(text == nil ? nil : task)
                }
            }
        }
    }

    private static func capture(pid: pid_t) async -> String? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
              let window = content.windows
                .filter({ $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 200 })
                .max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })
        else { return nil }
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width)
        config.height = Int(window.frame.height)
        config.showsCursor = false
        guard let image = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window),
                                                                     configuration: config) else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return String(lines.joined(separator: "\n").prefix(3000))
    }
}
