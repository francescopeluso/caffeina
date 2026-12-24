import AppKit
import SwiftUI

extension Color {
    static let ink = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.96, green: 0.94, blue: 0.92, alpha: 1)
            : NSColor(srgbRed: 0.15, green: 0.10, blue: 0.07, alpha: 1)
    })
    static let onInk = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.15, green: 0.10, blue: 0.07, alpha: 1)
            : .white
    })
    static let rainbow: [Color] = stride(from: 0.0, through: 1.0, by: 1.0 / 8).map {
        Color(hue: $0, saturation: 0.32, brightness: 1)
    }
}

struct Iridescence<S: Shape>: View {
    let shape: S
    var width: CGFloat = 2
    var glow: CGFloat = 0
    var angle: Angle = .zero

    var body: some View {
        let gradient = AngularGradient(colors: Color.rainbow, center: .center, angle: angle)
        ZStack {
            if glow > 0 {
                shape.stroke(gradient, lineWidth: width * 3).blur(radius: glow).opacity(0.6)
            }
            shape.stroke(gradient, lineWidth: width)
        }
        .allowsHitTesting(false)
    }
}

private struct WindowProbe: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    final class Probe: NSView {
        var onWindow: (NSWindow?) -> Void = { _ in }
        override func viewDidMoveToWindow() {
            let w = window
            DispatchQueue.main.async { [onWindow] in onWindow(w) }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let v = Probe()
        v.onWindow = onWindow
        return v
    }

    func updateNSView(_ nsView: Probe, context: Context) {}
}

struct PanelView: View {
    @Environment(Caffeine.self) private var c
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass
    @State private var spin = 0.0
    @State private var window: NSWindow?
    @State private var visible = false

    var body: some View {
        GlassEffectContainer(spacing: 2) {
            VStack(spacing: 12) {
                Hero(glass: glass)
                Durations(glass: glass)
                AgentsCard()
                Options()
                Footer()
            }
        }
        .padding(14)
        .frame(width: 328)
        .overlay {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !visible || !c.isAwake || reduceMotion)) { tl in
                Iridescence(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), width: 2, glow: 6,
                            angle: .degrees(spin + (reduceMotion ? 0 : (tl.date.timeIntervalSinceReferenceDate * 18).truncatingRemainder(dividingBy: 360))))
                    .opacity(c.isAwake ? 0.45 : 0)
            }
            .ignoresSafeArea()
        }
        .background(WindowProbe { w in
            window = w
            visible = w?.occlusionState.contains(.visible) ?? false
        })
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { n in
            guard let w = n.object as? NSWindow, w === window else { return }
            visible = w.occlusionState.contains(.visible)
        }
        .animation(.spring(duration: 0.5, bounce: 0.22), value: c.session)
        .animation(.easeInOut(duration: 0.6), value: c.isAwake)
        .onChange(of: c.isAwake) { _, awake in
            withAnimation(.easeOut(duration: awake ? 1.4 : 0.8)) { spin += awake ? 360 : -120 }
        }
    }
}

private struct Hero: View {
    @Environment(Caffeine.self) private var c
    let glass: Namespace.ID

    var body: some View {
        HStack(spacing: 14) {
            CupMark(awake: c.isAwake)
                .frame(width: 66, height: 66)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(c.isAwake ? "Awake" : "Caffeina")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                Text(headline)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            .animation(.snappy, value: headline)
            .animation(.snappy, value: detail)

            Spacer(minLength: 0)

            VStack(spacing: 8) {
                Button(action: c.toggle) {
                    Image(systemName: "power")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Color.ink).opacity(c.isAwake ? 1 : 0))
                        .symbolEffect(.bounce, value: c.isAwake)
                }
                .buttonStyle(.plain)
                .foregroundStyle(c.isAwake ? Color.onInk : .primary)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("power", in: glass)
                .help(c.session == .off ? "Keep awake until turned off (⌃⌥⌘C)" : "Turn off (⌃⌥⌘C)")
                .accessibilityLabel(c.session == .off ? "Keep awake" : "Turn off")

                if c.remaining != nil {
                    Button { c.extend(minutes: 15) } label: {
                        Text("+15")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .frame(width: 42, height: 22)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .glassEffectID("extend", in: glass)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .accessibilityLabel("Add 15 minutes")
                }
            }
        }
        .padding(.horizontal, 4)
        .overlay(alignment: .bottom) {
            if let progress = c.progress {
                GeometryReader { g in
                    Capsule().fill(Color.primary.opacity(0.08))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Color.ink).frame(width: max(3, g.size.width * progress))
                        }
                }
                .frame(height: 3)
                .padding(.leading, 84)
                .padding(.trailing, 64)
                .offset(y: 6)
                .animation(.linear(duration: 1), value: progress)
                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
            }
        }
    }

    private var headline: String {
        guard let reason = c.reason else { return "Off" }
        switch reason {
        case .session(.until): return Format.countdown(c.remaining ?? 0)
        case .session(.agents): return c.busyAgents.isEmpty ? "Waiting" : "Brewing"
        case .held: return "Held"
        default: return "On"
        }
    }

    private var detail: String {
        guard let reason = c.reason else { return "Sleeps as usual" }
        switch reason {
        case .session(.indefinite): return "Until you turn it off"
        case .session(.until(let end, _)): return "Until \(Format.clock(end))"
        case .session(.agents):
            if let left = c.agentReleaseIn { return "Lets go in \(Format.countdown(left))" }
            return "While agents work"
        case .session(.off): return ""
        case .held(let tags): return "By " + tags.joined(separator: ", ")
        case .power: return "On power adapter"
        case .app(let name): return "While \(name) is open"
        }
    }
}

struct CupMark: View {
    var awake: Bool
    @State private var pop = 0

    var body: some View {
        Image(systemName: awake ? "cup.and.heat.waves.fill" : "moon.zzz.fill")
            .font(.system(size: 28, weight: .medium))
            .foregroundStyle(Color.ink.opacity(awake ? 1 : 0.45))
            .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp.byLayer), options: .nonRepeating))
            .symbolEffect(.bounce.up.byLayer, value: pop)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassEffect(.regular, in: .circle)
            .scaleEffect(awake ? 1 : 0.92)
            .animation(.spring(duration: 0.5, bounce: 0.4), value: awake)
            .onChange(of: awake) { _, on in if on { pop += 1 } }
    }
}

private struct Durations: View {
    @Environment(Caffeine.self) private var c
    let glass: Namespace.ID

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Caffeine.presets, id: \.self) { m in
                let on = selected(m)
                Button { on ? c.set(.off) : c.keepAwake(minutes: m) } label: {
                    Text(Format.short(TimeInterval(m * 60)))
                        .font(.system(size: 13, weight: on ? .bold : .medium, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(Capsule().fill(Color.ink).opacity(on ? 1 : 0))
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .foregroundStyle(on ? Color.onInk : .primary)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("preset-\(m)", in: glass)
                .accessibilityLabel("Keep awake for \(Format.preset(m))")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func selected(_ m: Int) -> Bool {
        if case .until(_, let total) = c.session { return Int(total) == m * 60 }
        return false
    }
}

private struct AgentsCard: View {
    @Environment(Caffeine.self) private var c

    private var on: Bool {
        if case .agents = c.session { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { on ? c.set(.off) : c.untilAgentsFinish() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "apple.terminal.fill")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(on ? Color.ink : Color.primary.opacity(0.08)))
                        .foregroundStyle(on ? Color.onInk : .primary)
                        .symbolEffect(.bounce, value: on)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Until agents finish").font(.system(size: 13, weight: .semibold))
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(on ? Color.ink : .secondary.opacity(0.6))
                        .contentTransition(.symbolEffect(.replace))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])

            if on && !agents.isEmpty {
                Flow(spacing: 6) {
                    ForEach(agents, id: \.self) { name in
                        AgentPill(name: name, busy: c.busyAgents.contains(name))
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(10)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    private var agents: [String] {
        c.runningAgents.union(c.busyAgents).union(c.holds.keys).sorted()
    }

    private var subtitle: String {
        guard on else { return "While coding agents work" }
        if c.runningAgents.isEmpty && c.holds.isEmpty { return "No agents running yet" }
        return c.busyAgents.isEmpty ? "Everyone's idle" : "\(c.busyAgents.count) working"
    }
}

private struct Flow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(subviews, width: proposal.width ?? .infinity)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            if let last = rows.last, last.width + spacing + size.width <= width {
                rows[rows.count - 1].items.append(i)
                rows[rows.count - 1].width += spacing + size.width
                rows[rows.count - 1].height = max(last.height, size.height)
            } else {
                rows.append(([i], size.width, size.height))
            }
        }
        return rows
    }
}

private struct AgentPill: View {
    let name: String
    let busy: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "circle.fill")
                .font(.system(size: 6))
                .foregroundStyle(busy ? Color.ink : .secondary.opacity(0.5))
                .symbolEffect(.pulse, options: .repeating, isActive: busy)
            Text(name).font(.system(size: 11, weight: .medium, design: .monospaced)).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(busy ? 0.1 : 0.05)))
        .animation(.smooth, value: busy)
    }
}

private struct Options: View {
    @Environment(Caffeine.self) private var c

    var body: some View {
        @Bindable var c = c
        HStack(spacing: 8) {
            Tile(symbol: c.keepDisplay ? "sun.max.fill" : "moon.zzz.fill",
                 title: "Display", value: c.keepDisplay ? "Stays on" : "Can sleep",
                 on: $c.keepDisplay)
            Tile(symbol: "powerplug.portrait.fill",
                 title: "On power", value: c.autoOnPower ? "Stay awake" : "Off",
                 on: $c.autoOnPower)
        }
    }
}

private struct Tile: View {
    let symbol: String
    let title: String
    let value: String
    @Binding var on: Bool

    var body: some View {
        Button { on.toggle() } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(on ? Color.ink : Color.primary.opacity(0.08)))
                    .foregroundStyle(on ? Color.onInk : .primary)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.system(size: 12, weight: .semibold))
                    Text(value).font(.system(size: 11)).foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        .animation(.spring(duration: 0.35, bounce: 0.3), value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct Footer: View {
    var body: some View {
        HStack {
            FooterButton(title: "Settings…", symbol: "gearshape") { SettingsWindow.show() }
            Spacer()
            FooterButton(title: "Quit", symbol: "power.circle", tint: .red) { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 2)
    }
}

private struct FooterButton: View {
    let title: String
    let symbol: String
    var tint: Color? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill((tint ?? .primary).opacity(hover ? (tint == nil ? 0.08 : 0.16) : 0)))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint.map { AnyShapeStyle($0.opacity(hover ? 1 : 0.75)) } ?? AnyShapeStyle(hover ? .primary : .secondary))
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}
