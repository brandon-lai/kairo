import Foundation

/// One reading of the on-device signals. Derived values only.
public struct AttentionSample: Sendable {
    public var now: Date
    public var bundleId: String?
    public var appName: String?
    public var idleSeconds: TimeInterval
    public var inCall: Bool
    public var calendarMeeting: Bool
    public var presenting: Bool

    public init(now: Date, bundleId: String?, appName: String? = nil, idleSeconds: TimeInterval,
                inCall: Bool = false, calendarMeeting: Bool = false, presenting: Bool = false) {
        self.now = now
        self.bundleId = bundleId
        self.appName = appName
        self.idleSeconds = idleSeconds
        self.inCall = inCall
        self.calendarMeeting = calendarMeeting
        self.presenting = presenting
    }
}

public enum WorkApps {
    /// Editors, IDEs, terminals and design tools. Moving between these is one task;
    /// leaving them for anything else after a stretch of work is a breakpoint.
    public static let bundlePrefixes: [String] = [
        "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.exafunction.windsurf", "dev.zed.Zed",
        "com.apple.dt.Xcode", "com.jetbrains.", "com.google.android.studio", "com.sublimetext.", "com.panic.Nova",
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp", "com.mitchellh.ghostty", "net.kovidgoyal.kitty",
        "org.alacritty", "io.alacritty", "com.github.wez.wezterm", "com.figma.Desktop", "com.openai.codex",
        "com.anthropic.claudefordesktop", "md.obsidian", "com.apple.iWork.Pages", "com.microsoft.Word",
    ]

    public static let terminals: [String] = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp", "com.mitchellh.ghostty", "net.kovidgoyal.kitty",
        "org.alacritty", "io.alacritty", "com.github.wez.wezterm",
    ]

    public static let callApps: [String] = [
        "us.zoom.xos", "com.microsoft.teams", "com.microsoft.teams2", "com.apple.FaceTime", "com.cisco.webexmeetingsapp",
        "com.webex.meetingmanager",
    ]

    public static let presentationApps: [String] = ["com.apple.iWork.Keynote", "com.microsoft.Powerpoint"]

    public static func isWork(_ bundleId: String?) -> Bool {
        guard let b = bundleId else { return false }
        return bundlePrefixes.contains { b.hasPrefix($0) }
    }

    public static func isTerminal(_ bundleId: String?) -> Bool {
        guard let b = bundleId else { return false }
        return terminals.contains { b.hasPrefix($0) }
    }

    static func streakKey(_ bundleId: String?) -> String {
        isWork(bundleId) ? "work" : (bundleId ?? "unknown")
    }
}

/// Turns signal samples into an attention state and the breakpoints between tasks.
public final class AttentionEngine {
    public var settings: KairoSettings
    public private(set) var state: AttentionState = .lightWork
    public private(set) var streakStart: Date?
    public private(set) var lastBreakpoint: Date?
    private var streakKey: String?
    private var streakApp: String?
    private var pauseFired = false
    private var wasMeeting = false
    private var wasAway = false
    private var idleReset = false

    /// The stretch of work that just ended at an app-switch breakpoint, for a circle-back card.
    public private(set) var endedStretch: (app: String, start: Date, end: Date)?

    public init(settings: KairoSettings) {
        self.settings = settings
    }

    public func focusLength(at now: Date) -> TimeInterval {
        guard let s = streakStart else { return 0 }
        return now.timeIntervalSince(s)
    }

    /// External breakpoints (a commit, a test pass, "I'm free") open a between-tasks window
    /// and start a new stretch.
    public func noteBreakpoint(at now: Date) {
        lastBreakpoint = now
        streakStart = now
    }

    @discardableResult
    public func update(_ s: AttentionSample) -> [Breakpoint] {
        var out: [Breakpoint] = []
        let now = s.now
        endedStretch = nil

        let meeting = s.inCall || s.calendarMeeting || s.presenting
        if wasMeeting && !meeting { out.append(.meetingEnded) }
        wasMeeting = meeting

        let away = s.idleSeconds >= settings.awaySeconds
        if wasAway && !away { out.append(.returned) }
        wasAway = away

        let key = WorkApps.streakKey(s.bundleId)
        if key != streakKey {
            if streakKey == "work", key != "work", let start = streakStart, now.timeIntervalSince(start) >= 180, !meeting {
                out.append(.appSwitch)
                endedStretch = (streakApp ?? "your editor", start, now)
            }
            streakKey = key
            streakStart = now
        }
        if key == "work" { streakApp = s.appName ?? streakApp }

        if s.idleSeconds >= settings.pauseBreakpointSeconds {
            if !pauseFired && !away && !meeting && focusLength(at: now) - s.idleSeconds >= 120 {
                out.append(.inputPause)
            }
            pauseFired = true
            idleReset = true
        } else if s.idleSeconds < 5 {
            pauseFired = false
            if idleReset {
                // A real pause breaks the stretch; focus has to be rebuilt.
                streakStart = now
                idleReset = false
            }
        }

        if !out.isEmpty { lastBreakpoint = now }

        if meeting {
            state = .inMeeting
        } else if away {
            state = .away
        } else if s.idleSeconds >= settings.pauseBreakpointSeconds {
            state = .betweenTasks
        } else if let lb = lastBreakpoint, now.timeIntervalSince(lb) < settings.betweenTasksSeconds {
            state = .betweenTasks
        } else if focusLength(at: now) >= settings.deepFocusMinutes * 60 {
            state = .deepFocus
        } else {
            state = .lightWork
        }
        return out
    }

    /// For tests and the demo: force a state without samples.
    public func force(_ state: AttentionState) {
        self.state = state
    }
}
