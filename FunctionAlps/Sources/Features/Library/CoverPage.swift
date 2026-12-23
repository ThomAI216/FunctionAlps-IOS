import SwiftUI

/// A page under its cover: back and the title on the moving picture, then the content. `sheet`: the cream slides over the picture
/// (a track). `melt`: the picture itself melts into the cream, without an edge (an article).
struct CoverPage<Head: View, Content: View>: View {
    enum Style: Equatable { case sheet, melt }

    /// Nil until the page knows what it is about: the ground stands alone.
    let cover: LibraryCover?
    let style: Style
    var backLabel: String? = nil
    var place = CoverPlace(x: 0.5, y: 0.4, reach: 158)
    var height: CGFloat = 486
    var bottom: CGFloat = FASpacing.navBarClearance
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    /// How far the melting picture goes on behind the first words, and over how long it melts.
    private static var beyond: CGFloat { 80 }
    private static var meltLength: CGFloat { 150 }

    var body: some View {
        ScrollView(showsIndicators: false) {
            page.steadyWidth()
        }
        .ignoresSafeArea(edges: .top)
        .clockVeil()
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var page: some View {
        switch style {
        case .sheet:
            VStack(spacing: 0) {
                top.background { picture.clipped().stretchesOnPull() }
                words
                    .padding(.top, 26)
                    .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)) }
                    .reportsUnderClock()
                    .padding(.top, -30)
            }
        case .melt:
            VStack(spacing: 0) {
                top.background(alignment: .top) {
                    picture
                        .mask { melting }
                        .padding(.bottom, -Self.beyond)
                        .stretchesOnPull()
                }
                words
                    .padding(.top, 36)
                    .reportsUnderClock()
            }
            .background { FloatGround() }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 20)
            .padding(.bottom, bottom)
            .frame(maxWidth: .infinity, minHeight: 420, alignment: .topLeading)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibraryBackButton(label: backLabel) { dismiss() }
            Spacer(minLength: style == .melt ? 250 : 200)
            VStack(alignment: .leading, spacing: 6) { head }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .padding(.bottom, style == .melt ? 88 : 58)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
    }

    private var picture: some View {
        ZStack {
            CoverGround(theme: cover?.theme ?? .foundations, lamp: UnitPoint(x: CGFloat(place.x), y: CGFloat(place.y)))
            if let cover { CoverArt(kind: cover.art, place: place, fade: style == .melt ? .article : .page) }
        }
        .allowsHitTesting(false)
    }

    /// Opaque behind the title, whatever its size, then gone over a fixed length.
    private var melting: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(stops: [
                .init(color: .black, location: 0), .init(color: .black.opacity(0.8), location: 0.25), .init(color: .black.opacity(0.44), location: 0.5),
                .init(color: .black.opacity(0.14), location: 0.75), .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.meltLength)
        }
    }
}

/// The line over the title and the serif title of a cover page.
struct CoverPageTitle: View {
    var eyebrow: String? = nil
    let title: String
    var size: CGFloat = 42

    var body: some View {
        if let eyebrow, !eyebrow.isEmpty {
            Text(eyebrow).font(FATypography.sans(15, relativeTo: .callout))
                .fixedSize(horizontal: false, vertical: true)
        }
        Text(title).font(FATypography.display(size, relativeTo: .largeTitle))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
