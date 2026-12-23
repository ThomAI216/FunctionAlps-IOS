import SwiftUI

// What the pages on `PaperScene` share: the drawing in the corner of the colour, and a hairline block on the sheet.

/// The page's one moving drawing, at the top right of the colour; the words stand under it (`wordsAtFoot`).
struct PaperArt: View {
    let kind: FineArtKind

    init(_ kind: FineArtKind) { self.kind = kind }

    var body: some View {
        FineArt(kind)
            .frame(width: 160, height: 160)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, 48)
            .padding(.trailing, 10)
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
