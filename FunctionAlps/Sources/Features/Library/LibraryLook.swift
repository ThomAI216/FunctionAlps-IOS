import SwiftUI

// The Library's look: a colour field with one fine drawing per topic, the cream sheet sliding over it, hairline rows.

extension LibraryTopicArt {
    /// The colour field of a topic.
    static func look(for topic: String?) -> FuelGround.Look {
        switch LibraryLogic.topicKey(topic) {
        case "sommeil": .vitamins
        case "nutrition": .fattyAcids
        case "stress": .minerals
        case "mouvement": .energy
        case "energie": .sun
        case "hormones": .protein
        case "inflammation": .night
        default: .green
        }
    }
}

/// A pushed Library page: back, the drawing and the words on a colour field, then `sheet` on cream.
struct LibraryScene<Art: View, Head: View, Sheet: View>: View {
    let look: FuelGround.Look
    var backLabel: String? = nil
    var heroHeight: CGFloat = 380
    var bottom: CGFloat = FASpacing.navBarClearance
    @ViewBuilder let art: Art
    @ViewBuilder let head: Head
    @ViewBuilder let sheet: Sheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    top
                    VStack(alignment: .leading, spacing: 0) {
                        sheet
                        #if DEBUG
                        Color.clear.frame(height: 0).id("showcase.end")
                        #endif
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 26)
                    .padding(.bottom, bottom)
                    .frame(maxWidth: .infinity, minHeight: 420, alignment: .topLeading)
                    .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)) }
                    .reportsUnderClock()
                    .padding(.top, -30)
                }
                .steadyWidth()
            }
            .ignoresSafeArea(edges: .top)
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "showcase.steps", on: .cardMiddle) }
            .task { await Showcase.scroll(proxy, to: "showcase.end", on: .cardBottom, anchor: UnitPoint(x: 0.5, y: 0.88)) }
            .task { await Showcase.scroll(proxy, to: "showcase.end", on: .focusAction, anchor: UnitPoint(x: 0.5, y: 0.88)) }
            #endif
        }
        .clockVeil()
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibraryBackButton(label: backLabel) { dismiss() }
            Spacer(minLength: 16)
            VStack(alignment: .leading, spacing: 6) { head }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .padding(.bottom, 56)
        .frame(maxWidth: .infinity, minHeight: heroHeight, alignment: .topLeading)
        .background {
            ZStack {
                FuelGround(look)
                art
            }
            .clipped()
            .allowsHitTesting(false)
            .stretchesOnPull()
        }
    }
}

struct LibraryBackButton: View {
    var label: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                if let label { Text(label).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1) }
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
    }
}

/// A topic's drawing placed in a hero, faded where the words stand under it.
struct LibraryHeroArt: View {
    let kind: FineArt.Kind
    var alignment: Alignment = .topTrailing
    var width: CGFloat = 260
    var height: CGFloat = 240

    var body: some View {
        FineArt(kind)
            .frame(width: width, height: height)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .padding(.top, 64)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}

/// The eyebrow and serif title of a hero.
struct LibraryHeroTitle: View {
    var eyebrow: String? = nil
    let title: String

    var body: some View {
        if let eyebrow, !eyebrow.isEmpty {
            Text(eyebrow).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
        Text(title).font(FATypography.display(36, relativeTo: .largeTitle))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A thick white progress line on a colour field.
struct LibraryHeroProgress: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.28))
                Capsule().fill(Color.white).frame(width: geo.size.width * CGFloat(max(0, min(1, fraction))))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A small pill: translucent white on a colour field.
struct LibraryPill: View {
    let text: String

    var body: some View {
        Text(text).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white)
            .padding(.horizontal, 13).padding(.vertical, 6)
            .frame(minHeight: 32)
            .background(Color.white.opacity(0.16), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1) }
    }
}

/// The small square of colour with a topic's drawing that leads a row.
struct LibraryArtTile: View {
    let kind: FineArt.Kind
    let look: FuelGround.Look

    var body: some View {
        FuelGround(look)
            .overlay { FineArt(kind).padding(9) }
            .frame(width: 62, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// What stands at the end of a Library row.
enum LibraryRowEnd: Equatable {
    case chevron, locked, read, new
}

/// A hairline row: the topic's tile, the title, one quiet line.
struct LibraryArtRow: View {
    var topic: String? = nil
    var kind: FineArt.Kind? = nil
    let title: String
    var subtitle: String = ""
    var end: LibraryRowEnd = .chevron
    let onPress: () -> Void

    var body: some View {
        Button(action: onPress) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    LibraryArtTile(kind: kind ?? LibraryTopicArt.art(for: topic).kind, look: LibraryTopicArt.look(for: topic))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        if !subtitle.isEmpty {
                            Text(subtitle).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    endMark
                }
                .padding(.vertical, 12)
                PlanRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, subtitle, endWords].filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var endMark: some View {
        switch end {
        case .chevron: PlanChevron()
        case .locked: PlanChevron(symbol: "lock.fill")
        case .read:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 24)).foregroundStyle(HomeTheme.day.green).accessibilityHidden(true)
        case .new:
            HStack(spacing: 8) {
                Circle().fill(HomeTheme.day.green).frame(width: 8, height: 8)
                PlanChevron()
            }
        }
    }

    private var endWords: String {
        switch end {
        case .chevron, .locked: ""
        case .read: String(localized: "library.day.read", defaultValue: "Read")
        case .new: String(localized: "library.sent.new", defaultValue: "Not opened yet")
        }
    }
}
