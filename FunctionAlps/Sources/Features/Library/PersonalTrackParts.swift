import SwiftUI

// The pieces of a personal mini track's page.

/// When it was sent, the title, how far along: white on the colour field.
struct PersonalTrackHero: View {
    let title: String
    let sentAt: Date
    let done: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CoverPageTitle(eyebrow: PersonalTrackLogic.heroEyebrow(sentAt: sentAt), title: title, size: 38)
            if total > 0 {
                Text(PersonalTrackLogic.progressLabel(done: done, total: total))
                    .font(FATypography.sans(15, .medium, relativeTo: .subheadline)).padding(.top, 4)
                LibraryHeroProgress(fraction: Double(PersonalTrackLogic.progressFraction(done: done, total: total)))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The practitioner's own letter: plain text, line breaks kept.
struct PractitionerNote: View {
    let intro: String
    let words: PractitionerWords

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(String(localized: "personalTrack.noteFrom", defaultValue: "A note from")) \(words.noteName)")
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            Text(intro)
                .font(FATypography.display(22, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink).lineSpacing(4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One step on the line: the dot (a tick when done, filled in the middle when current), the line down to the next
/// dot (filled once the step is done), and the step's row.
struct PathStepRow<Content: View>: View {
    let step: PersonalTrackStep
    let isLast: Bool
    @ViewBuilder let content: Content

    private let dot: CGFloat = 30

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                dotView
                if !isLast {
                    Rectangle()
                        .fill(HomeTheme.day.green.opacity(step.state == .done ? 1 : 0.18))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: dot)
            .padding(.top, 7)
            .accessibilityHidden(true)
            content
                .padding(.bottom, isLast ? 0 : 8)
        }
    }

    @ViewBuilder
    private var dotView: some View {
        ZStack {
            switch step.state {
            case .done:
                Circle().fill(HomeTheme.day.green)
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
            case .current:
                Circle().strokeBorder(HomeTheme.day.green, lineWidth: 1.5)
                Circle().fill(HomeTheme.day.green).padding(7)
            case .upcoming:
                Circle().strokeBorder(HomeTheme.day.green.opacity(0.4), lineWidth: 1.5)
            }
        }
        .frame(width: dot, height: dot)
    }
}

/// The step the member is on: the only one drawn large.
struct CurrentItemCard: View {
    struct Secondary {
        let title: String
        let action: () -> Void
    }

    let title: String
    let item: PersonalTrackItem
    let primary: () -> Void
    let secondary: Secondary?

    private var isAction: Bool { if case .action = item.kind { true } else { false } }

    private var cover: LibraryCover { LibraryCovers.cover(slug: item.slug ?? "", title: title) }

    var body: some View {
        CoverCard(cover: cover, place: CoverPlace(x: 0.6, y: 0.26, reach: 66), fade: .lesson, radius: 36, minHeight: 300) { words }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text((isAction
                  ? String(localized: "library.badge.action", defaultValue: "Action")
                  : String(localized: "library.badge.resource", defaultValue: "Resource")) + " · " + String(localized: "personalTrack.today", defaultValue: "Today"))
                .font(FATypography.sans(15, relativeTo: .footnote))
            Text(title)
                .font(FATypography.display(26, relativeTo: .title2))
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            FuelButton(title: isAction ? String(localized: "bank.add", defaultValue: "Add to my plan")
                                       : String(localized: "personalTrack.read", defaultValue: "Read it"), onDeep: true, action: primary)
                .padding(.top, 8)
            if let secondary {
                Button(action: secondary.action) {
                    Text(secondary.title).font(FATypography.sans(16, .semibold, relativeTo: .body))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.white.opacity(0.18), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 116)
    }
}

/// A step on the path: its title and kind on one row.
struct CollapsedStepRow: View {
    let title: String
    let kindLabel: String
    let done: Bool
    let onPress: () -> Void

    var body: some View {
        Button(action: onPress) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Text(kindLabel).font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([title, kindLabel, done ? String(localized: "personalTrack.done", defaultValue: "Done") : ""].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

/// The last step, once reached: tell the practitioner what changed.
struct CheckInCard: View {
    let words: PractitionerWords
    let onWrite: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "personalTrack.checkin.kind", defaultValue: "Check-in") + " · " + String(localized: "personalTrack.today", defaultValue: "Today"))
                .font(FATypography.sans(15, relativeTo: .footnote))
            Text(words.checkInTitle)
                .font(FATypography.display(26, relativeTo: .title2))
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            FuelButton(title: words.writeButton, onDeep: true, action: onWrite)
        }
        .fuelGroundCard(.green, radius: 36)
    }
}
