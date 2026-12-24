import SwiftUI

/// A meal: its words and "analysing" at once, then its name, what it brings, how it sat. The arrow unfolds it where it stands: its amounts, corrected
/// here. "How was it?" is answered here too. The meal's own page is one quiet tap further.
struct OrbiMealCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let id: String?
    let row: MealLog?
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    @State private var feels = false
    @State private var edits = false

    /// The card is green at every hour here: the signs are inked for that ground.
    private static let ground = MealGround.lunch

    private var content: MealCardContent? {
        guard let row, row.status == .complete else { return nil }
        return MealCardContent(meal: row, felt: nil, profile: model.member?.profile, today: ISO8601.dayString(Date(), calendar: .current))
    }

    var body: some View {
        let content = self.content
        VStack(spacing: 12) {
            whole(content)
            if feels, let id { MealFeltSection(mealId: id).offGround() }
        }
    }

    private func unfold() { withAnimation(reduceMotion ? nil : .spring(duration: 0.4)) { open.toggle(); edits = false } }

    private func whole(_ content: MealCardContent?) -> some View {
        OrbiDeepCard(tone: .meal) {
            VStack(alignment: .leading, spacing: 0) {
                Text(content?.when ?? OrbiTitles.kind(.meal)).font(FATypography.sans(14, relativeTo: .subheadline)).monospacedDigit().opacity(0.95)
                Text(name(content)).font(FATypography.display(26, relativeTo: .title2)).padding(.top, 4)
                if let content { read(content) } else { unread }
                OrbiRule().padding(.top, 12).padding(.bottom, 4)
                OrbiCardFoot(model: model, card: card, says: true)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .fuelClock()
        .accessibilityElement(children: .contain)
    }

    private func name(_ content: MealCardContent?) -> String { content?.name ?? card.act.words ?? OrbiTitles.kind(.meal) }

    private func page() { if let id { router.push(.meal(id)) } }

    private func react() { withAnimation(reduceMotion ? nil : .spring(duration: 0.4)) { feels.toggle() } }

    @ViewBuilder
    private func read(_ content: MealCardContent) -> some View {
        if !content.signs.isEmpty { MealSignRow(signs: content.signs, ground: Self.ground).padding(.top, 18) }
        if open {
            FuelInstrumentRow(shares: content.shares, large: true, namesInColour: true, ground: Self.ground)
                .padding(.horizontal, -6).padding(.top, 20)
                .transition(.opacity)
            if edits, let row {
                OrbiMealFoods(model: model, ref: card.ref, row: row) { edits = false }.padding(.top, 16)
            } else {
                HStack {
                    OrbiLink(title: String(localized: "orbi.meal.edit", defaultValue: "Change the amounts")) { edits = true }
                    Spacer()
                    OrbiLink(title: MealCardCopy.see, action: page)
                }
                .padding(.top, 8)
            }
        }
        HStack(spacing: 8) {
            MealFeltButton(felt: nil, action: react)
            Spacer(minLength: 0)
            Button(action: unfold) {
                Image(systemName: "chevron.down").font(.system(size: 18, weight: .light)).rotationEffect(.degrees(open ? 180 : 0)).opacity(0.8)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -10)
            .accessibilityLabel(open ? MealCardCopy.fold : MealCardCopy.unfold)
        }
        .padding(.top, 16)
    }

    private var waits: String? {
        switch row?.status {
        case .needsInput: String(localized: "orbi.meal.say", defaultValue: "I need a little more about this one.")
        case .failed: String(localized: "orbi.meal.stopped", defaultValue: "The analysis didn't finish.")
        default: card.state == .working ? MealCardCopy.status(.identifying)?.text : nil
        }
    }

    @ViewBuilder
    private var unread: some View {
        HStack(alignment: .center, spacing: 14) {
            FineArt(.cloud).frame(width: 64, height: 64)
            if let waits { Text(waits).font(FATypography.sans(15, .medium, relativeTo: .subheadline)) }
        }
        .padding(.top, 12)
        if row?.status == .needsInput, card.state != .working {
            OrbiLineField(prompt: String(localized: "orbi.meal.say.prompt", defaultValue: "How much, or what was in it"), label: String(localized: "messages.send", defaultValue: "Send message")) { words in
                model.amend(card.ref) { $0.words = words }
            }
            .padding(.top, 12)
        } else if row?.status == .failed, card.state != .working {
            OrbiLink(title: String(localized: "action.retry", defaultValue: "Try again")) { model.retry(card.ref) }
        }
    }
}

/// A check-in: one signal is a slim card, two or three are squares, four or more are the whole check-in (`OrbiCheckinSaved`).
struct OrbiCheckinCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let day: String
    let signals: [SignalKind]
    let slim: Bool
    @Environment(\.groundInk) private var inks

    private func correct() { model.corrects.insert(card.ref) }
    private func step(_ signal: SignalKind) -> Int? { model.checkins[day]?.step(signal) }
    private func word(_ signal: SignalKind) -> String { step(signal).map { SignalText.word(signal, $0) } ?? "" }

    var body: some View {
        if model.corrects.contains(card.ref) {
            OrbiCheckinHand(model: model, card: card, day: day, signals: signals)
        } else if signals.count == 1, let signal = signals.first {
            OrbiSlimCard(model: model, card: card, title: SignalText.title(signal), detail: word(signal), tone: OrbiTone(signal), figure: OrbiCardWords.figure(signal), open: correct)
        } else if slim {
            OrbiSlimCard(model: model, card: card, title: OrbiTitles.kind(.checkin), detail: signals.map { SignalText.title($0) }.joined(separator: ", "),
                         tone: .sleep, figure: .art(.sleep), open: correct)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                OrbiSignalGrid(signals: signals, step: step, near: [])
                HStack(spacing: 24) {
                    OrbiLink(title: String(localized: "orbi.checkin.correct", defaultValue: "Correct it"), action: correct)
                    OrbiCardFoot(model: model, card: card)
                }
                .padding(.horizontal, 6)
            }
            .foregroundStyle(inks.ink)
        }
    }
}

/// The same answers on their sliders: what the member moves here is theirs, and Orbi never writes over it.
struct OrbiCheckinHand: View {
    let model: OrbiModel
    let card: OrbiCard
    let day: String
    let signals: [SignalKind]
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let checkin = model.checkins[day] {
                ForEach(signals) { signal in
                    CheckinCard(model: checkin, kind: signal, dark: paint.dark, open: .constant(false), brief: true, slim: signals.count > 2, paint: paint)
                }
            }
            HStack(spacing: 24) {
                OrbiLink(title: String(localized: "action.done", defaultValue: "Done")) { model.leaveHand(card.ref) }
                OrbiCardFoot(model: model, card: card)
            }
            .padding(.horizontal, 6)
            OrbiOfferError(model: model, key: card.ref)
        }
        .foregroundStyle(inks.ink)
    }
}
