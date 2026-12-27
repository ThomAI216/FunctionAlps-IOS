import SwiftUI

// What the pages on `PaperScene` share: the drawing in the corner of the colour, and a hairline block on the sheet.

/// The page's one moving drawing, at the top right of the colour; the words stand under it (`wordsAtFoot`).
struct PaperArt: View {
    let kind: FineArtKind

    init(_ kind: FineArtKind) { self.kind = kind }

    var body: some View {
        FineArt(kind)
            .frame(width: 208, height: 208)
            // Fainter towards the words under it.
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .black.opacity(0.3), location: 1)], startPoint: .top, endPoint: .bottom))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, 40)
            .padding(.trailing, -24)
    }
}

/// One part of a page on the cream: its lines, then a hairline. No card.
struct PaperBlock<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            content.frame(maxWidth: .infinity, alignment: .leading)
            PlanRule()
        }
    }
}
