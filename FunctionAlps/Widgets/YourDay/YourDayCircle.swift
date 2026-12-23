import SwiftUI
import UIKit
import WidgetKit

/// The day's circle with the drawing of the moment in its middle; Orbi's orb while nothing is due.
struct YourDayCircle: View {
    let day: YourDaySnapshot
    let minute: Int
    let art: YourDaySnapshot.Art?

    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let side: CGFloat = min(proxy.size.width, proxy.size.height)
            shown(side)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// On a clear or tinted Home Screen the system paints a widget in one colour; a picture can keep its own.
    @ViewBuilder
    private func shown(_ side: CGFloat) -> some View {
        if rendering == .accented, let picture = picture(side) {
            kept(picture, side: side)
        } else {
            face(side)
        }
    }

    @ViewBuilder
    private func kept(_ picture: UIImage, side: CGFloat) -> some View {
        if #available(iOS 18.0, *) {
            Image(uiImage: picture)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: side, height: side)
        } else {
            face(side)
        }
    }

    @MainActor
    private func picture(_ side: CGFloat) -> UIImage? {
        guard side > 1 else { return nil }
        let renderer = ImageRenderer(content: face(side))
        renderer.scale = displayScale
        return renderer.uiImage
    }

    private func face(_ side: CGFloat) -> some View {
        // Sleep is a wide, low drawing.
        let wide: CGFloat = art == .sleep ? side * 0.62 : side * 0.54
        let tall: CGFloat = art == .sleep ? side * 0.34 : side * 0.54
        return ZStack {
            YourDayDial(day: day, minute: minute)
                .frame(width: side, height: side)
            drawing
                .frame(width: wide, height: tall)
        }
        .frame(width: side, height: side)
    }

    /// A widget cannot play a drawing: each entry shows it a little further on.
    @ViewBuilder
    private var drawing: some View {
        if let kind = Self.kind(art) {
            let time: Double = 2 + Double(minute) / 5 * 0.45
            Canvas { context, size in
                guard size.width > 1, size.height > 1 else { return }
                var brush = FineBrush(context: context, tint: .white, size: size, t: time)
                FineScene.draw(kind, with: &brush)
            }
        } else {
            orb
        }
    }

    private var orb: some View {
        Canvas { context, size in
            let side: Double = Double(min(size.width, size.height)) * 0.86
            let scale: Double = side / FAOrbMath.box
            let cx: Double = Double(size.width) / 2
            let cy: Double = Double(size.height) / 2
            for dot in FAOrbMath.wave(t: FAOrbMath.t0) {
                let r: Double = dot.r * scale
                let box = CGRect(x: cx + dot.x * scale - r, y: cy + dot.y * scale - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: box), with: .color(Color.white.opacity(dot.a)))
            }
        }
    }

    private static func kind(_ art: YourDaySnapshot.Art?) -> FineArtKind? {
        switch art {
        case .food?: .citrus
        case .move?: .move
        case .walk?: .stride
        case .breath?: .breath
        case .mind?: .mind
        case .sun?: .sun
        case .sleep?: .sleep
        case .plan?, nil: nil
        }
    }
}
