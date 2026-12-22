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

/// The follow-along video with its one line.
struct WorkoutVideoCard: View {
    let videoID: String
    let title: String
    let startRequest: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // No preview image: nothing is fetched from YouTube until the member asks to play.
            TrainingMediaView(media: .youtube(id: videoID), thumbnail: nil, title: title, startRequest: startRequest)
            Text(String(localized: "training.video.follow", defaultValue: "Follow along from start to finish"))
                .font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 14)
        }
        .workoutSurface()
    }
}

/// Front and back of the body beside the names of the muscles (under them when the text is large).
struct WorkoutMusclesCard: View {
    let primary: [String]
    let secondary: [String]

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        layout {
            HStack(spacing: 2) {
                figure(.front)
                figure(.back)
            }
            VStack(alignment: .leading, spacing: 14) {
                if !primary.isEmpty {
                    legend(color: Color(hex: 0xF28A45), title: String(localized: "training.muscles.mainShort", defaultValue: "Main"), keys: primary)
                }
                if !secondary.isEmpty {
                    legend(color: Color(hex: 0xF6CDAE), title: String(localized: "training.muscles.also", defaultValue: "Also working"), keys: secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 18)
        .workoutSurface()
    }

    private func figure(_ side: BodySide) -> some View {
        WorkoutBodyFigure(side: side, primary: primary, secondary: secondary)
            .frame(width: 84, height: 84 / WorkoutBodyFigure.aspect)
    }

    private func legend(color: Color, title: String, keys: [String]) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Circle().fill(color).frame(width: 10, height: 10).padding(.top, 5)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                Text(keys.map(BodyMap.label).joined(separator: ", "))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(FAColor.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// What you need, as pills that wrap.
struct WorkoutEquipmentPills: View {
    let keys: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            ForEach(keys, id: \.self) { key in
                Text(TrainingLogic.equipmentLabel(key))
                    .font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(FAColor.forestDark)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(FAColor.forestGlow, in: Capsule())
            }
        }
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
