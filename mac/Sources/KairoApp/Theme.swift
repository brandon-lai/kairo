import AppKit
import SwiftUI
import KairoCore

/// The notch's atoms. Hex values are the steel and amber ramps in DESIGN.md.
enum K {
    static func hex(_ v: UInt32, _ a: Double = 1) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255,
              blue: Double(v & 0xff) / 255, opacity: a)
    }

    // The surface has to match the hardware notch it grows out of, so it is true black.
    static let notch = Color.black
    static let ink = hex(0xeff3f6)          // steel-100, 18.8:1 on black
    static let dim = hex(0x989fa7)          // steel-400, 7.9:1 on black, 5.4:1 on control
    static let faint = hex(0x737b84)        // steel-500, 4.9:1 on black; never on a fill
    static let well = hex(0x161a1e)         // steel-900
    static let rule = hex(0x1f2329)         // steel-850
    static let control = hex(0x292e34)      // steel-800
    static let controlHover = hex(0x3f464d) // steel-700
    static let amber = hex(0xffb42c)        // amber-400
    static let amberHover = hex(0xffcc68)   // amber-300
    static let onAmber = hex(0x0b0f13)      // steel-950, 10.8:1 on amber-400
    static let red = hex(0xf17264)          // red-400
    static let green = hex(0x68ca80)        // green-400

    /// Neutral steel to amber as the oldest wait approaches the max hold (PRD: notch colour as a signal).
    /// The glow shifts from neutral toward amber as the oldest wait grows (steel-400 → amber-400).
    static func warmth(_ w: Double) -> Color { mix(0x989fa7, 0xffb42c, w) }

    /// The held dot is always amber; it brightens as the wait grows (amber-600 → amber-400).
    static func dot(_ w: Double) -> Color { mix(0xd27908, 0xffb42c, w) }

    private static func mix(_ a: UInt32, _ b: UInt32, _ w: Double) -> Color {
        let t = max(0, min(1, w))
        func ch(_ v: UInt32, _ shift: UInt32) -> Double { Double((v >> shift) & 0xff) }
        func m(_ shift: UInt32) -> Double { (ch(a, shift) + (ch(b, shift) - ch(a, shift)) * t) / 255 }
        return Color(.sRGB, red: m(16), green: m(8), blue: m(0), opacity: 1)
    }

    /// Agent text can carry `inline code`; render it as code rather than showing the backticks.
    static func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }

    static let title = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 13)
    static let bodyStrong = Font.system(size: 13, weight: .medium)
    static let small = Font.system(size: 12)
    static let mono = Font.system(size: 12, design: .monospaced)
    static let digits = Font.system(size: 12, weight: .semibold).width(.condensed).monospacedDigit()
    /// The departures-board status column.
    static let flap = Font.system(size: 11, weight: .bold).width(.condensed)

    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Opening: a critically damped spring, no overshoot. Closing is quicker than opening.
    static var open: Animation { reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 1) }
    static var close: Animation { reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: 0.2) }
    static let press = Animation.easeOut(duration: 0.15)
}

struct KButton: ButtonStyle {
    enum Kind { case primary, secondary, quiet, danger }
    var kind: Kind = .secondary

    func makeBody(configuration: Configuration) -> some View {
        KButtonBody(configuration: configuration, kind: kind)
    }
}

private struct KButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: KButton.Kind
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false

    var body: some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(minHeight: 28)
            .foregroundStyle(foreground)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed && enabled && !K.reduceMotion ? 0.96 : 1)
            .opacity(enabled ? 1 : 0.45)
            .animation(K.press, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: hover)
            .onHover { hover = $0 && enabled }
    }

    private var fill: Color {
        switch kind {
        case .primary: hover ? K.amberHover : K.amber
        case .secondary: hover ? K.controlHover : K.control
        case .quiet: hover ? K.control : .clear
        case .danger: hover ? K.controlHover : K.control
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary: K.onAmber
        case .secondary: K.ink
        case .quiet: hover ? K.ink : K.dim
        case .danger: K.red
        }
    }
}

/// One word in the status column, like a flap on a departures board.
struct Flap: View {
    let text: String
    var color: Color = K.dim
    var body: some View {
        Text(text.uppercased())
            .font(K.flap)
            .tracking(0.5)
            .foregroundStyle(color)
            .frame(width: 64, alignment: .leading)
            .lineLimit(1)
    }
}

/// A command or a quoted draft, set in a recessed well.
struct Well: View {
    let text: String
    var mono = true
    var body: some View {
        Text(text)
            .font(mono ? K.mono : K.body)
            .foregroundStyle(K.ink)
            .lineLimit(3)
            .textSelection(.enabled)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(K.well))
    }
}

/// The field used to answer an agent in place.
struct ReplyField: View {
    let placeholder: String
    @Binding var text: String
    var submit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(K.faint), axis: .vertical)
                .textFieldStyle(.plain)
                .font(K.body)
                .foregroundStyle(K.ink)
                .lineLimit(1...4)
                .focused($focused)
                .onSubmit(submit)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(K.well))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(focused ? K.amber : K.controlHover, lineWidth: 1))
            Button("Send", action: submit)
                .buttonStyle(KButton(kind: .primary))
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

/// Content enters with opacity and a 4px blur; movement only when motion is allowed.
struct BlurFade: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        content
            .opacity(active ? 0 : 1)
            .blur(radius: active && !K.reduceMotion ? 4 : 0)
            .offset(y: active && !K.reduceMotion ? -6 : 0)
    }
}

extension AnyTransition {
    static var blurFade: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(active: true), identity: BlurFade(active: false))
                .animation(.easeOut(duration: 0.22).delay(0.06)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }
}

/// The black shape that grows out of the notch: concave flares at the top, rounded bottom corners.
struct NotchShape: Shape {
    var flare: CGFloat
    var bottom: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, bottom) }
        set { flare = newValue.first; bottom = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        let f = min(flare, r.width / 4), b = min(bottom, (r.height - f) / 2, (r.width - 2 * f) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + f, y: r.minY + f), control: CGPoint(x: r.minX + f, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + f, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + f + b, y: r.maxY), control: CGPoint(x: r.minX + f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - f, y: r.maxY - b), control: CGPoint(x: r.maxX - f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f, y: r.minY + f))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - f, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// The corner pill: the same surface for displays without a notch.
struct PillShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }
    func path(in r: CGRect) -> Path {
        Path(roundedRect: r, cornerRadius: min(radius, r.height / 2), style: .continuous)
    }
}

extension AgentThread {
    /// A permission ask leads with what the agent says it's doing; the command goes in a well below it.
    var headline: String {
        if ask?.kind == .permission, ask?.command != nil, let d = detail?.trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty {
            return awaitingYou && !d.hasSuffix("?") ? d + "?" : d
        }
        return awaitingYou ? (ask?.question ?? title) : title
    }

    var agentLine: String {
        [agent.name, repoName].compactMap { $0 }.joined(separator: " · ")
    }
}
