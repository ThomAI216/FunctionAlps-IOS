import SwiftUI

/// "How it connects": the names around this signal, and light travelling along the threads the way the influence goes.
/// The thickness is the strength of the evidence. A tap on a name opens that signal's page; VoiceOver reads the sentences.
struct SignalWebCard: View {
    let web: SignalWeb
    let intro: String?
    let open: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        AboutCard(theme: .other) {
            VStack(alignment: .leading, spacing: 16) {
                if typeSize.isAccessibilitySize {
                    sentences
                } else {
                    GeometryReader { geo in map(scale: geo.size.width / web.size.width) }
                        .aspectRatio(web.size.width / web.size.height, contentMode: .fit)
                        // The names were placed for the full width of the card.
                        .padding(.horizontal, -22)
                }
                VStack(alignment: .leading, spacing: 8) {
                    if let intro { Text(intro).font(FATypography.sans(16, relativeTo: .body)) }
                    if !typeSize.isAccessibilitySize {
                        Text(String(localized: "signal.about.connects.light",
                                    defaultValue: "Light travels the way the influence goes. The thicker the thread, the stronger the evidence."))
                            .font(FATypography.sans(14, relativeTo: .footnote))
                    }
                }
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func map(scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            SignalWebThreads(web: web)
                .accessibilityElement()
                .accessibilityLabel(web.summary)
            Text(web.centre.name)
                .font(.custom(FATypography.displayFace, fixedSize: (web.centre.name.count > 9 ? 21 : 25) * scale))
                .fixedSize()
                .position(at(web.centre.center, scale))
                .accessibilityHidden(true)
            ForEach(web.nodes, id: \.key) { node in
                Button { open(node.key) } label: {
                    Text(node.name)
                        .font(.custom(FATypography.sansSemiboldFace, fixedSize: 16 * scale))
                        .fixedSize()
                        .frame(minWidth: 72, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SignalAboutKey(rawValue: node.key)?.linkTitle ?? node.name)
                .position(at(node.center, scale))
            }
        }
    }

    private func at(_ point: CGPoint, _ scale: CGFloat) -> CGPoint { CGPoint(x: point.x * scale, y: point.y * scale) }

    /// At the largest text sizes a map of small names helps nobody: the sentences stand in full, each opening its signal.
    private var sentences: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(web.threads.enumerated()), id: \.offset) { _, thread in
                Button { open(thread.from == web.centre.key ? thread.to : thread.from) } label: {
                    Text(web.sentence(thread))
                        .font(FATypography.sans(16, relativeTo: .body))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct SignalWebThreads: View {
    let web: SignalWeb
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let time: Double = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in
                context.scaleBy(x: size.width / web.size.width, y: size.height / web.size.height)
                for (i, thread) in web.threads.enumerated() { Self.draw(thread, phase: time / 5 + Double(i) * 0.37, in: &context) }
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
    }

    private static func draw(_ thread: SignalWeb.Thread, phase: Double, in context: inout GraphicsContext) {
        let strength = thread.evidence.strength
        var path = Path()
        path.move(to: thread.start)
        path.addQuadCurve(to: thread.end, control: thread.control)
        let ink = Color.white.opacity(0.3 + 0.24 * strength)
        context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: CGFloat(0.8 + 1.5 * strength), lineCap: .round))
        // Three lights, growing on their way: the direction reads even when they stand still.
        for k in 0..<3 {
            let part: Double = (phase + Double(k) / 3 + 0.17).truncatingRemainder(dividingBy: 1)
            let point = thread.point(CGFloat(part))
            let radius: CGFloat = CGFloat((1.6 + 1.3 * strength) * (0.6 + 0.6 * part))
            let alpha: Double = min(1, min(part, 1 - part) * 7)
            let spot = CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius)
            context.fill(Path(ellipseIn: spot.insetBy(dx: -radius, dy: -radius)), with: .color(Color.white.opacity(0.2 * alpha)))
            context.fill(Path(ellipseIn: spot), with: .color(Color.white.opacity(alpha)))
        }
    }
}
