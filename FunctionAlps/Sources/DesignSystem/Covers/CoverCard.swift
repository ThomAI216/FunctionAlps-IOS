import SwiftUI

/// A cover with its words: the ground, the drawing, then white words at the foot. It grows with the text, never cuts it.
struct CoverCard<Words: View>: View {
    let cover: LibraryCover
    var place = CoverPlace()
    var fade: CoverFade? = .card
    var radius: CGFloat = 34
    var minHeight: CGFloat = 200
    var padding: CGFloat = 20
    /// Takes the height it is offered, so covers side by side end together.
    var fills = false
    @ViewBuilder let words: Words

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        words
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.white)
            .padding(padding)
            .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: fills ? .infinity : nil, alignment: .bottomLeading)
            .background { CoverBack(cover: cover, place: place, fade: fade) }
            .clipShape(shape)
            .overlay { CoverRim(radius: radius) }
            .contentShape(shape)
    }
}

/// The ground and the drawing together.
struct CoverBack: View {
    let cover: LibraryCover
    var place = CoverPlace()
    var fade: CoverFade? = nil

    var body: some View {
        ZStack {
            CoverGround(theme: cover.theme, lamp: UnitPoint(x: CGFloat(place.x), y: CGFloat(place.y)))
            CoverArt(kind: cover.art, place: place, fade: fade)
        }
    }
}

/// The thin light around a cover, stronger at its top.
struct CoverRim: View {
    let radius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.4), Color.white.opacity(0.16), Color.white.opacity(0.16)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A small square cover, without words. `pale`: what is still to come, in the theme's own ink on a light ground.
struct CoverTile: View {
    let cover: LibraryCover
    var side: CGFloat = 62
    var pale = false

    private var radius: CGFloat { side * 0.29 }
    private var place: CoverPlace { CoverPlace(x: 0.5, y: 0.5, reach: Double(side) * 0.37) }

    var body: some View {
        ZStack {
            if pale {
                CoverPaleGround(theme: cover.theme, radius: radius)
                CoverArt(kind: cover.art, place: place, tint: Color(hex: cover.theme.ink))
            } else {
                CoverBack(cover: cover, place: place)
                CoverRim(radius: radius)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The light ground with a dashed edge of something still to come.
struct CoverPaleGround: View {
    let theme: CoverTheme
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let ink = Color(hex: theme.ink)
        shape.fill(Color(hex: 0xFAF8F5))
            .overlay { shape.fill(ink.opacity(0.07)) }
            .overlay { shape.strokeBorder(ink.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
