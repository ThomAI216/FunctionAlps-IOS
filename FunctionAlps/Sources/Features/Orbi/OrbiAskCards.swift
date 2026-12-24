import SwiftUI

// What waits for the member's yes: a changed day, several dates, money, a letter. Nothing of it is written, or leaves, before the tap.

/// The small circle with the change, and the two answers.
struct OrbiPlanCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let plan: OrbiPlan

    var body: some View {
        OrbiDeepCard(tone: .plan) {
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(FATypography.display(27, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                DayDial(day: DialDay(plan.after), size: 190, center: .none).frame(maxWidth: .infinity)
                ForEach(plan.lines, id: \.self) { Text($0).font(FATypography.sans(17, relativeTo: .body)).monospacedDigit() }
                OrbiCardFoot(model: model, card: card, says: true)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var title: String {
        plan.usual ? String(localized: "orbi.plan.week", defaultValue: "Change your usual week?") : String(localized: "orbi.plan.today", defaultValue: "Change today?")
    }
}

/// Dates that leave the usual week, or money paid.
struct OrbiAskCard<Tools: View>: View {
    let model: OrbiModel
    let card: OrbiCard
    let title: String
    let detail: String
    var note: String?
    let tone: OrbiTone
    let figure: OrbiFigure
    /// To change it before the yes.
    @ViewBuilder let tools: Tools
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        OrbiDeepCard(tone: tone) {
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(FATypography.display(27, relativeTo: .title))
                    Text(detail).font(FATypography.sans(16, relativeTo: .body)).monospacedDigit()
                }
                .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 118)
                .frame(minHeight: 84, alignment: .topLeading)
                .accessibilityElement(children: .combine)
                if card.state == .asks { tools.padding(.top, 8) }
                if let note, card.state == .asks { Text(note).font(FATypography.sans(14.5, relativeTo: .footnote)).padding(.top, 6) }
                OrbiCardFoot(model: model, card: card, says: true).padding(.top, 14)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topTrailing) {
                if !typeSize.isAccessibilitySize { OrbiFigureView(figure: figure).frame(width: 104, height: 84) }
            }
        }
    }
}

/// A letter to the team, as it would go: read it, change it, send it. The only place where Orbi's words leave for a person, and only by this button.
struct OrbiLetterCard: View {
    let model: OrbiModel
    let card: OrbiCard
    @Environment(AppRouter.self) private var router
    @State private var signed: String?
    @State private var draft: String?
    @FocusState private var writing: Bool

    private var words: String { card.act.words ?? "" }
    private var key: String { card.ref + "|sent" }
    private var sent: Bool { model.added.contains(key) }

    var body: some View {
        OrbiDeepCard(tone: .plan) {
            VStack(alignment: .leading, spacing: 0) {
                head
                if draft == nil { reading } else { editing }
                if card.state == .declined { OrbiCardFoot(model: model, card: card).padding(.top, 14) } else if sent { gone } else if draft == nil { buttons } else { changed }
                OrbiOfferError(model: model, key: key)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: words) { signed = await model.letter(card.ref) }
        .onAppear { if words.isEmpty, draft == nil { draft = "" } }
    }

    private var head: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "orbi.letter.to", defaultValue: "To")).font(FATypography.sans(14, relativeTo: .subheadline))
                Text(String(localized: "orbi.letter.team", defaultValue: "Your FunctionAlps team")).font(FATypography.display(24, relativeTo: .title2))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FineArt(.talk).frame(width: 128, height: 64)
        }
        .accessibilityElement(children: .combine)
    }

    private var reading: some View {
        Text(signed ?? words).font(FATypography.sans(18, relativeTo: .body)).lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 22)
            .textSelection(.enabled)
    }

    private var editing: some View {
        TextField(OrbiTitles.kind(.message), text: Binding(get: { draft ?? "" }, set: { draft = $0 }), axis: .vertical)
            .focused($writing)
            .font(FATypography.sans(18, relativeTo: .body)).lineSpacing(6).tint(Color.white)
            .padding(14)
            .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.35), lineWidth: 1) }
            .padding(.top, 18)
    }

    private var buttons: some View {
        VStack(spacing: 2) {
            FuelButton(title: String(localized: "orbi.letter.send", defaultValue: "Send"), busy: model.busy.contains(key)) { model.sendLetter(card.ref) }
                .padding(.top, 22)
            HStack {
                OrbiLink(title: String(localized: "orbi.letter.edit", defaultValue: "Change it")) { draft = words; writing = true }
                Spacer()
                OrbiLink(title: String(localized: "orbi.letter.leave", defaultValue: "Don't send")) { model.leaveIt(card.ref) }
            }
            .padding(.horizontal, 6)
            .disabled(model.busy.contains(key))
        }
    }

    private var changed: some View {
        HStack {
            OrbiLink(title: String(localized: "action.cancel", defaultValue: "Cancel")) { if words.isEmpty { model.leaveIt(card.ref) } else { draft = nil } }
            Spacer()
            OrbiLink(title: String(localized: "action.done", defaultValue: "Done")) { keep() }
        }
        .padding(.horizontal, 6).padding(.top, 8)
    }

    private func keep() {
        let text = (draft ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        model.reword(card.ref, text)
        draft = nil
    }

    private var gone: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(OrbiLogWords.sent, systemImage: "checkmark").font(FATypography.sans(15.5, .semibold, relativeTo: .callout)).padding(.top, 18)
            OrbiLink(title: String(localized: "orbi.ache.messages", defaultValue: "See it in Messages")) { router.push(.messages) }
        }
    }
}
