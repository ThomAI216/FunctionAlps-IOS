import SwiftUI

/// The fixed form about an ache (`OrbiAche`, docs/orbi.md). The same notice for everybody, from the start. Only the button sends.
struct OrbiAcheView: View {
    let model: OrbiModel
    let ref: String
    let form: OrbiAche
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    private var editable: Bool { form.sending == .notSent || form.sending == .failed }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            panel
            if form.sending == .sent { after }
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(form.area.title).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
            words(OrbiAche.first, strong: true)
            words(OrbiAche.notice, strong: false)
            if editable || form.sending == .sending {
                question(OrbiAche.sinceQuestion) {
                    ForEach(OrbiAche.Since.allCases, id: \.self) { value in
                        choice(value.title, form.since == value) { model.editAche(ref) { $0.since = value } }
                    }
                }
                question(OrbiAche.startQuestion) {
                    ForEach(OrbiAche.Start.allCases, id: \.self) { value in
                        choice(value.title, form.start == value) { model.editAche(ref) { $0.start = value } }
                    }
                }
                question(OrbiAche.signsQuestion) {
                    ForEach(OrbiAche.Sign.allCases, id: \.self) { value in
                        choice(value.title, form.signs.contains(value)) { model.editAche(ref) { $0.toggle(value) } }
                    }
                }
                if form.sending == .failed {
                    words(String(localized: "orbi.ache.failed", defaultValue: "It didn't send. Try again."), strong: true)
                }
                TalkButton(title: String(localized: "orbi.ache.send", defaultValue: "Send to my team"), theme: theme, main: true, busy: form.sending == .sending) {
                    Task { await model.sendAche(ref) }
                }
                .disabled(!form.complete || form.sending == .sending)
                .opacity(form.complete ? 1 : 0.45)
            } else {
                words(String(localized: "orbi.ache.sent", defaultValue: "Your team has been told."), strong: true)
                TalkLink(title: String(localized: "orbi.ache.messages", defaultValue: "See it in Messages"), theme: theme) { router.push(.messages) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .modifier(HomeGlass(theme: theme, radius: 26))
    }

    /// Only once it was sent.
    @ViewBuilder
    private var after: some View {
        if form.offersMobility {
            let exercises = form.exercises(from: model.exercises ?? [])
            if !exercises.isEmpty {
                Text(String(localized: "orbi.ache.mobility", defaultValue: "Gentle mobility for every day"))
                    .font(FATypography.display(23, relativeTo: .title2)).foregroundStyle(theme.ink)
                OrbiExercises(model: model, ref: ref, key: ref + "|routine", items: exercises, area: form.area.title, theme: theme)
            }
        } else {
            words(String(localized: "orbi.ache.aside", defaultValue: "I'm leaving exercises aside: see a professional first."), strong: true)
        }
    }

    private func words(_ text: String, strong: Bool) -> some View {
        Text(text).font(FATypography.sans(15, strong ? .semibold : .regular, relativeTo: .callout)).foregroundStyle(strong ? theme.ink : theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func question<Choices: View>(_ title: String, @ViewBuilder _ choices: () -> Choices) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(FATypography.display(21, relativeTo: .title3)).foregroundStyle(theme.ink)
            FuelFlow { choices() }
        }
    }

    private func choice(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, on ? .semibold : .regular, relativeTo: .callout))
                .foregroundStyle(on ? Color.white : theme.ink)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(on ? theme.button : theme.chip, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!editable)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
