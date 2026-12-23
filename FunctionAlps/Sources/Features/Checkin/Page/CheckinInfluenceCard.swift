import SwiftUI

/// The last card of the morning's feelings: what is behind all of them, asked once.
struct CheckinInfluenceCard: View {
    let model: CheckinPageModel
    let theme: HomeTheme

    var body: some View {
        let questions = model.sheet.influences
        if !questions.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                Text(String(localized: "checkin.influence.title", defaultValue: "What influenced all of this?"))
                    .font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ForEach(questions) { question in
                    CheckinItemView(model: model, item: .question(question), ink: CheckinCardInk(kind: .motivation, waiting: true, dark: theme.dark))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .modifier(HomeGlass(theme: theme, radius: 36))
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .transition(.opacity)
            .id("influence")
        }
    }
}
