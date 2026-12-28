import SwiftUI

extension LibraryMarkdown {
    /// What the reader lays out: a block, or pictures that follow one another and are turned like pages.
    enum Piece: Equatable, Sendable {
        case block(Block)
        case pages([Page])
    }

    struct Page: Equatable, Sendable {
        let src: String
        let alt: String
    }

    /// Three pictures in a row, with nothing written between them, are the pages of a carousel. One or two stay figures, as before.
    static func pieces(_ blocks: [Block]) -> [Piece] {
        var out: [Piece] = []
        var row: [Page] = []
        func close() {
            if row.count >= 3 { out.append(.pages(row)) } else { out += row.map { .block(.image(src: $0.src, alt: $0.alt)) } }
            row = []
        }
        for block in blocks {
            if case .image(let src, let alt) = block { row.append(Page(src: src, alt: alt)); continue }
            close()
            out.append(.block(block))
        }
        close()
        return out
    }
}

/// The pages of a carousel in an article (4:5, each with its own words drawn on it): turned with the thumb, the next one showing at the edge.
struct ArticleCarousel: View {
    let pages: [LibraryMarkdown.Page]
    @State private var at: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                        ArticleCarouselPage(page: page)
                            .containerRelativeFrame(.horizontal) { width, _ in max(0, width - 26) }
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $at)
            .scrollClipDisabled()
            HStack(spacing: 6) {
                ForEach(pages.indices, id: \.self) { index in
                    let on = index == (at ?? 0)
                    Capsule().fill(HomeTheme.day.ink.opacity(on ? 0.75 : 0.2)).frame(width: on ? 18 : 6, height: 6)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: at)
            .accessibilityHidden(true)
        }
        .padding(.vertical, 14)
    }
}

private struct ArticleCarouselPage: View {
    let page: LibraryMarkdown.Page
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Color(hex: 0x1A1A16, opacity: 0.06)
            .aspectRatio(4 / 5, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if failed {
                    // The words of the page, when its picture does not come.
                    Text(page.alt).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).padding(24)
                } else {
                    ProgressView().tint(FAColor.forestSoft)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(page.alt)
            .accessibilityAddTraits(.isImage)
            .task(id: page.src) {
                guard let url = URL(string: page.src) else { failed = true; return }
                let small = LibraryLogic.storageThumbnail(url, width: 1080, height: 1350) ?? url
                if let got = await RemoteImageCache.shared.image(for: small) { image = got } else { failed = true }
            }
    }
}
