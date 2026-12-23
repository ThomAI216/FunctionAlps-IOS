import SwiftUI

/// A small Orbi under the circle with one line about the moment (owner, 2026-12-23). A tap opens the check-in, already listening.
struct HomeOrbiAsk: View {
    let line: String
    let onTell: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        Button(action: onTell) {
            layout {
                FAOrbMark(size: 76, tone: .white).allowsHitTesting(false)
                Text(DayNow.broken(line))
                    .font(FATypography.display(22, relativeTo: .title2))
                    .foregroundStyle(Color.white)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)
            }
            .frame(minHeight: 88)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }
}
