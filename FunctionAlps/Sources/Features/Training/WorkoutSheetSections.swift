import SwiftUI

/// The blocks of the workout page's cream sheet: each a serif heading over one white surface or plain lines.
struct WorkoutSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(FATypography.display(23, relativeTo: .title2)).foregroundStyle(FAColor.ink)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// The sheet's white card: rounded, with a soft green-tinted shadow.
    func workoutSurface() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: FACornerRadius.xl, style: .continuous))
            .shadow(color: FAColor.forestDark.opacity(0.12), radius: 14, y: 8)
    }
}

/// The follow-along video: its preview, one line, and whose video it is.
struct WorkoutVideoCard: View {
    let videoID: String
    let title: String
    /// The YouTube channel, when the practice's description names it.
    let channel: String?
    let startRequest: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrainingMediaView(media: .youtube(id: videoID), thumbnail: nil, title: title, startRequest: startRequest)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "training.video.follow", defaultValue: "Follow along from start to finish"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                if let channel {
                    Text(String(localized: "training.video.channel", defaultValue: "\(channel) on YouTube"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(FAColor.inkSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
        .workoutSurface()
    }
}

/// What you need, as pills that wrap.
struct WorkoutEquipmentPills: View {
    let keys: [String]

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(keys, id: \.self) { key in
                Text(TrainingLogic.equipmentLabel(key))
                    .font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(FAColor.forestDark)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(FAColor.forestGlow, in: Capsule())
            }
        }
    }
}

/// Why this workout: the practitioner's note for the day it was planned, the workout's goal, and its description. All
/// of it the practice's own words.
struct WorkoutWhy: View {
    let note: String?
    let goal: String?
    let paragraphs: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let note {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "“\(note)”").font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(FAColor.ink)
                    Text(String(localized: "training.why.from", defaultValue: "From your practitioner"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(FAColor.inkSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let goal {
                Text(goal).font(FATypography.sans(16, .medium, relativeTo: .headline)).foregroundStyle(FAColor.ink)
            }
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                Text(TrainingLogic.inline(paragraph)).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(FAColor.ink)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Close-ups of the body, one per area the workout works, with the muscles' names under each. A light that comes from a
/// focus tag names areas only; one with no main muscle is a single picture of the whole body.
struct WorkoutAreas: View {
    let light: WorkoutLight
    /// The focus tags in words, for the single picture.
    let focus: String

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !light.fromFocus && !light.primary.isEmpty && !light.secondary.isEmpty { legend }
            if light.areas.isEmpty {
                wholeBody
            } else {
                let columns = light.areas.count == 1 || typeSize.isAccessibilitySize ? 1 : 2
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
                    ForEach(light.areas) { tile($0) }
                }
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 16) {
            key(Color(hex: 0xF88A48), String(localized: "training.muscles.mainShort", defaultValue: "Main"))
            key(Color(hex: 0xF8BE98), String(localized: "training.muscles.also", defaultValue: "Also working"))
        }
    }

    private func key(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 10, height: 10).accessibilityHidden(true)
            Text(title).font(FATypography.sans(13.5, relativeTo: .footnote)).foregroundStyle(FAColor.inkSecondary)
        }
    }

    private static let tileHeight: CGFloat = 176

    private func tile(_ area: BodyArea) -> some View {
        let primary = light.primary(in: area), secondary = light.secondary(in: area)
        let height: CGFloat = 430
        let y: CGFloat = min(0, 76 - WorkoutBodyFigure.focus(primary) * height)
        return picture(title: area.title,
                       detail: light.fromFocus ? nil : (primary + secondary).map(BodyMap.label).joined(separator: ", ")) {
            WorkoutBodyFigure(side: TrainingLogic.bodySide(for: primary), primary: primary, secondary: secondary)
                .frame(width: height * WorkoutBodyFigure.aspect, height: height)
                .offset(y: y)
        }
    }

    private var wholeBody: some View {
        picture(title: focus, detail: nil) {
            WorkoutBodyPair(light: light, height: 300).offset(y: 8)
        }
    }

    private func picture(title: String, detail: String?, @ViewBuilder body figure: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(FATypography.display(19, relativeTo: .title3))
            if let detail, !detail.isEmpty {
                Text(detail).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.85))
            }
        }
        .foregroundStyle(Color.white)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14).padding(.bottom, 12).padding(.top, 90)
        .frame(maxWidth: .infinity, minHeight: Self.tileHeight, maxHeight: .infinity, alignment: .bottomLeading)
        .background {
            ZStack {
                RadialGradient(colors: [Color(hex: 0x3F7050), Color(hex: 0x1B3726)], center: UnitPoint(x: 0.6, y: 0.35), startRadius: 0, endRadius: 190)
                Color.clear.overlay(alignment: .top, content: figure)
                LinearGradient(stops: [.init(color: WorkoutHero.ground.opacity(0), location: 0.4), .init(color: WorkoutHero.ground.opacity(0.92), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The practice's "what to take from it" lines.
struct WorkoutTakeaways: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(FAColor.forest).accessibilityHidden(true)
                    Text(TrainingLogic.inline(line)).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(FAColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
