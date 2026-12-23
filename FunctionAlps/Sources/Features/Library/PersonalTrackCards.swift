import SwiftUI

/// The Library's card for one personal track: its name, how many things it holds, the start of the message.
struct PersonalTrackCard: View {
    let track: PersonalTrack
    let unopened: Int
    let onPress: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        Button(action: onPress) {
            VStack(alignment: .leading, spacing: 8) {
                LibraryPill(text: unopened > 0 ? String(localized: "library.sent.newCount", defaultValue: "\(unopened) new") : PathwayCopy.eyebrow)
                Text(track.title)
                    .font(FATypography.display(26, relativeTo: .title2)).lineLimit(3)
                    .padding(.top, 28)
                if let preview = PersonalTrackLogic.introPreview(track.intro) {
                    Text(preview).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.92).lineLimit(3)
                }
                Text(PersonalTrackLogic.countLabel(track.items.count))
                    .font(FATypography.sans(15, relativeTo: .footnote)).opacity(0.92)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(Color.white)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 180, alignment: .bottomLeading)
            .background {
                ZStack(alignment: .topTrailing) {
                    FuelGround(.protein)
                    FineArt(.mind).frame(width: 160, height: 150)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(track.title)
    }
}

/// Under a practice message: the track it came with. A deep band ("Made for you", the title), then one tile per
/// pick, the count and an "Open" pill; one tap opens the track page.
struct PersonalTrackMessageCard: View {
    let summary: PersonalTrackSummary
    /// The practitioner's name when the thread knows it (it does not yet): "Made for you by Anna".
    var madeBy: String? = nil
    let onPress: () -> Void

    private let maxTiles = 6

    var body: some View {
        Button(action: onPress) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(eyebrow.uppercased())
                        .font(FATypography.sans(9, .bold, relativeTo: .caption2)).tracking(1.2).foregroundStyle(FAColor.forestMist)
                    Text(summary.title)
                        .font(FATypography.display(19, relativeTo: .title3)).foregroundStyle(.white)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [FAColor.forest, FAColor.forestDark], startPoint: .topLeading, endPoint: .bottomTrailing))
                HStack(spacing: 6) {
                    ForEach(Array(summary.actionFlags.prefix(maxTiles).enumerated()), id: \.offset) { _, isAction in
                        Image(systemName: isAction ? "checklist" : "book")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(FAColor.forest)
                            .frame(width: 30, height: 30)
                            .background(FAColor.forestGlow, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    if summary.actionFlags.count > maxTiles {
                        Text("+\(summary.actionFlags.count - maxTiles)")
                            .font(FATypography.sans(11, .semibold, relativeTo: .caption2)).foregroundStyle(FAColor.stone)
                    }
                    Spacer(minLength: 6)
                    Text(PersonalTrackLogic.picksLabel(summary.itemCount))
                        .font(FATypography.sans(11.5, relativeTo: .caption)).foregroundStyle(FAColor.stone)
                    Text(String(localized: "personalTrack.open", defaultValue: "Open"))
                        .font(FATypography.sans(12, .semibold, relativeTo: .caption)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(FAColor.forest, in: Capsule())
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.85))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(FAColor.forestSoft.opacity(0.28), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(eyebrow), \(PersonalTrackLogic.messageLabel(summary))")
        .accessibilityHint(String(localized: "personalTrack.open.hint", defaultValue: "Opens the track"))
    }

    private var eyebrow: String {
        let base = String(localized: "personalTrack.madeForYou", defaultValue: "Made for you")
        guard let madeBy, !madeBy.isEmpty else { return base }
        return String(localized: "personalTrack.madeForYouBy", defaultValue: "Made for you by \(madeBy)")
    }
}
