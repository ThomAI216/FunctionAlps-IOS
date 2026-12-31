import SwiftUI

/// What a held notification shows.
struct NoteCard: Equatable {
    var title: String
    var words: String
    var ground: OrbiGround
    /// A moment's supplements, by name: only once the phone is unlocked.
    var pills: [OrbiWidgetState.Pill] = []
}

/// A notification held open: Orbi on the sky of its hour, alive, and his words (owner, 2026-12-31: always Orbi, nothing else drawn).
struct NoteCardView: View {
    let card: NoteCard
    let width: CGFloat
    var tick: (OrbiWidgetState.Pill) -> Void = { _ in }

    static let edge: CGFloat = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FAOrbMark(size: card.pills.isEmpty ? 128 : 84, tone: .color(card.ground.orbColor))
                .padding(.leading, -9)
            OrbiTitle(text: card.title, width: width - Self.edge * 2, size: 31, maxLines: 3).padding(.top, 10)
            if card.pills.isEmpty {
                Text(card.words).font(FATypography.sans(17, relativeTo: .body)).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            } else {
                VStack(alignment: .leading, spacing: 0) { ForEach(card.pills, id: \.row) { row($0) } }.padding(.top, 8)
            }
        }
        .foregroundStyle(card.ground.ink)
        .padding(.horizontal, Self.edge)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(width: width, alignment: .leading)
        .background { OrbiGroundView(ground: card.ground) }
        .clipped()
    }

    private func row(_ pill: OrbiWidgetState.Pill) -> some View {
        Button { tick(pill) } label: {
            HStack(spacing: 12) {
                ZStack {
                    if pill.taken { Circle().fill(card.ground.ink) }
                    Circle().strokeBorder(card.ground.ink.opacity(pill.taken ? 1 : 0.75), lineWidth: 2)
                    if pill.taken { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(card.ground.dark ? Color(hex: 0x14231F) : Color.white) }
                }
                .frame(width: 26, height: 26)
                Text(verbatim: pill.name).font(FATypography.sans(17, .medium, relativeTo: .body)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(pill.taken ? .isSelected : [])
    }
}
