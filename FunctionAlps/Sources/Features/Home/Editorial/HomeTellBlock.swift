import SwiftUI

/// "Tell us about your day": five moving lines with the signals riding them, and the microphone. The lines are a drawing, not data.
struct HomeTellBlock: View {
    let theme: HomeTheme
    let onTell: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var topic: SignalKind?
    @State private var visible = true

    var body: some View {
        ZStack(alignment: .bottom) {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || !visible || scenePhase != .active)) { context in
                let time: Double = reduceMotion ? 2 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36_000)
                chart(time: time)
            }
            .frame(height: CGFloat(TellWaves.height))
            header.frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(height: 244)
        .modifier(HomeGlass(theme: theme, radius: 26))
        .modifier(OnScreenModifier(visible: $visible))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onTell) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FATypography.sans(19, .semibold, relativeTo: .headline)).foregroundStyle(theme.ink)
                    Text(String(localized: "home.tell.sub", defaultValue: "Talk or type, we fill in the rest"))
                        .font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                .lineLimit(2).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: onTell) {
                Image(systemName: "mic").font(.system(size: 20, weight: .medium)).foregroundStyle(Color.white)
                    .frame(width: 52, height: 52)
                    .background(theme.button, in: Circle())
                    .background { Circle().fill(theme.tint.opacity(0.12)).padding(-6) }
                    .background { Circle().fill(theme.tint.opacity(0.06)).padding(-12) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
        }
        .padding(.top, 18).padding(.leading, 20).padding(.trailing, 18)
    }

    private var title: String {
        switch topic {
        case nil: String(localized: "story.title", defaultValue: "Tell us about your day")
        case .sleep?: String(localized: "home.tell.sleep", defaultValue: "Tell us about your sleep")
        case .mood?: String(localized: "home.tell.mood", defaultValue: "Tell us about your mood")
        case .energy?: String(localized: "home.tell.energy", defaultValue: "Tell us about your energy")
        case .focus?: String(localized: "home.tell.focus", defaultValue: "Tell us about your focus")
        case .digestion?: String(localized: "home.tell.digestion", defaultValue: "Tell us about your digestion")
        }
    }

    private func chart(time: Double) -> some View {
        GeometryReader { geo in
            let sx = geo.size.width / CGFloat(TellWaves.width)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in draw(&context, sx: sx, time: time) }
                    .accessibilityHidden(true)
                ForEach(TellWaves.drawOrder) { kind in
                    let x = TellWaves.wave(kind).pillX
                    pill(kind).position(x: CGFloat(x) * sx, y: CGFloat(TellWaves.y(kind, x: x, time: time)))
                }
            }
        }
    }

    private func draw(_ context: inout GraphicsContext, sx: CGFloat, time: Double) {
        let height = CGFloat(TellWaves.height)
        var bars = Path()
        for (i, top) in TellWaves.barTops.enumerated() {
            let x = CGFloat(12 + 13 * i) * sx
            bars.move(to: CGPoint(x: x, y: height + 6))
            bars.addLine(to: CGPoint(x: x, y: CGFloat(top)))
        }
        context.stroke(bars, with: .color(Color(hex: 0x9BBFA8, opacity: theme.dark ? 0.2 : 0.38)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        for kind in TellWaves.drawOrder {
            var path = Path()
            for x in stride(from: 0.0, through: TellWaves.width, by: 7) {
                let point = CGPoint(x: CGFloat(x) * sx, y: CGFloat(TellWaves.y(kind, x: x, time: time)))
                if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            let line = theme.line(kind)
            let stops: [Gradient.Stop] = line.middle < 1
                ? [.init(color: line.from, location: 0), .init(color: line.to, location: CGFloat(line.middle)), .init(color: line.to, location: 1)]
                : [.init(color: line.from, location: 0), .init(color: line.from, location: 0.5), .init(color: line.to, location: 1)]
            let shading = GraphicsContext.Shading.linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: CGFloat(TellWaves.width) * sx, y: 0))
            var layer = context
            layer.opacity = topic == nil || topic == kind ? 0.9 : 0.22
            layer.stroke(path, with: shading, style: StrokeStyle(lineWidth: topic == kind ? 3.4 : CGFloat(TellWaves.lineWidth(kind)), lineCap: .round, lineJoin: .round))
        }
    }

    private func pill(_ kind: SignalKind) -> some View {
        let line = theme.line(kind)
        let on = topic == kind
        return Button {
            topic = on ? nil : kind
        } label: {
            HStack(spacing: 5) {
                Circle().fill(LinearGradient(colors: [line.from, line.to], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 8, height: 8)
                Text(SignalText.title(kind)).font(FATypography.sans(12, .semibold, relativeTo: .caption)).foregroundStyle(theme.ink)
            }
            .fixedSize()
            .padding(.leading, 8).padding(.trailing, 10).frame(height: 26)
            .background(theme.pill, in: Capsule())
            .overlay { Capsule().strokeBorder(on ? line.to : theme.tint.opacity(0.12), lineWidth: on ? 1.5 : 1) }
            .shadow(color: Color(hex: 0x16301F, opacity: 0.18), radius: 5, y: 3)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(SignalText.title(kind))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}
