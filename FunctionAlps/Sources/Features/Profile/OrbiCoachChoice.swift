import SwiftUI

/// How much Orbi speaks first, and whether he may send the one reminder. Kept on this phone.
struct OrbiCoachChoice: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var diary: OrbiCoachDiary?
    private let shelf = OrbiCoachStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "orbi.coach.title", defaultValue: "When Orbi speaks first")).font(FATypography.display(25, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
            Text(String(localized: "orbi.coach.sub", defaultValue: "One question at a time, twice a day at most, never at night. \"Not now\" holds for the day."))
                .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if let diary {
                ForEach(OrbiCoachDiary.Style.allCases, id: \.self) { style in row(style, on: diary.style == style) }
                if diary.style == .usual {
                    Toggle(isOn: Binding(get: { diary.reminds }, set: { on in reminds(on) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(localized: "orbi.coach.reminds", defaultValue: "He may remind me")).font(FATypography.sans(17, relativeTo: .body))
                            Text(String(localized: "orbi.coach.reminds.sub", defaultValue: "Only \"I have a question for you\", never what about")).font(FATypography.sans(15, relativeTo: .callout))
                        }
                    }
                    .tint(HomeTheme.day.button)
                    .padding(.vertical, 12)
                }
            }
        }
        .foregroundStyle(HomeTheme.day.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { diary = shelf.read(userId: dependencies.auth.currentUserId ?? "") }
    }

    private func row(_ style: OrbiCoachDiary.Style, on: Bool) -> some View {
        Button { change { $0.style = style } } label: {
            HStack(spacing: 14) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(style)).font(FATypography.sans(17, on ? .semibold : .regular, relativeTo: .body))
                    Text(line(style)).font(FATypography.sans(15, relativeTo: .callout))
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func title(_ style: OrbiCoachDiary.Style) -> String {
        switch style {
        case .usual: String(localized: "orbi.coach.usual", defaultValue: "As a coach")
        case .quiet: String(localized: "orbi.coach.quiet", defaultValue: "Quieter")
        case .off: String(localized: "orbi.coach.off", defaultValue: "Not at all")
        }
    }

    private func line(_ style: OrbiCoachDiary.Style) -> String {
        switch style {
        case .usual: String(localized: "orbi.coach.usual.sub", defaultValue: "He asks what matters to you and comes back to it")
        case .quiet: String(localized: "orbi.coach.quiet.sub", defaultValue: "Every third day at most")
        case .off: String(localized: "orbi.coach.off.sub", defaultValue: "He listens when you speak to him")
        }
    }

    private func reminds(_ on: Bool) {
        change { $0.reminds = on }
        if on { Task { await dependencies.notifications.askIfNeeded(); await dependencies.notifications.replan(snapshot: nil, wearables: nil) } }
    }

    private func change(_ how: (inout OrbiCoachDiary) -> Void) {
        guard let userId = dependencies.auth.currentUserId else { return }
        var now = shelf.read(userId: userId)
        how(&now)
        shelf.write(now)
        diary = now
        Task { await dependencies.notifications.replan(snapshot: nil, wearables: nil) }
    }
}
