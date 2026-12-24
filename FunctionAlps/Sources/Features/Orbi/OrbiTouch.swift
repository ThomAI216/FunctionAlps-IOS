import SwiftUI

// The small tools on a card: an amount up and down, how hard it was, how many, until when.

/// A label, and an amount between minus and plus.
struct OrbiStepper: View {
    let label: String
    let value: String
    var canLess = true
    var canMore = true
    let less: () -> Void
    let more: () -> Void
    @Environment(\.groundInk) private var inks

    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(FATypography.sans(15.5, relativeTo: .callout)).frame(maxWidth: .infinity, alignment: .leading)
            button("minus", canLess, less)
            Text(value).font(FATypography.sans(16.5, .semibold, relativeTo: .body)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 66)
                .contentTransition(.numericText())
            button("plus", canMore, more)
        }
        .foregroundStyle(inks.ink)
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canMore { more() }
            case .decrement: if canLess { less() }
            @unknown default: break
            }
        }
    }

    private func button(_ symbol: String, _ enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44)
                .background(Color.white.opacity(inks.onDark ? 0.14 : 0.6), in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// The words of a meal or a note, before they are written: put right here.
struct OrbiWordsEdit: View {
    let model: OrbiModel
    let card: OrbiCard
    @State private var text: String?
    @FocusState private var writing: Bool
    @Environment(\.groundInk) private var inks

    var body: some View {
        if let text {
            VStack(alignment: .trailing, spacing: 4) {
                TextField("", text: Binding(get: { text }, set: { self.text = $0 }), axis: .vertical)
                    .lineLimit(1...5).focused($writing)
                    .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(inks.ink).tint(inks.ink)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(Color.white.opacity(inks.onDark ? 0.12 : 0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityLabel(OrbiTitles.kind(card.act.type))
                OrbiLink(title: String(localized: "action.done", defaultValue: "Done")) { finish(text) }
            }
            .padding(.top, 10)
            .onAppear { writing = true }
        } else {
            OrbiLink(title: String(localized: "orbi.letter.edit", defaultValue: "Change it")) { text = card.act.words ?? "" }
        }
    }

    private func finish(_ words: String) {
        let now = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if !now.isEmpty, now != card.act.words { model.amend(card.ref) { $0.words = now } }
        text = nil
    }
}

/// A line written on a card, sent with its own button.
struct OrbiLineField: View {
    let prompt: String
    let label: String
    let onSend: (String) -> Void
    @State private var text = ""
    @Environment(\.groundInk) private var inks

    private var ready: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(inks.ink.opacity(0.85)), axis: .vertical)
                .lineLimit(1...4)
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(inks.ink).tint(inks.ink)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Color.white.opacity(inks.onDark ? 0.12 : 0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(inks.ink.opacity(0.3), lineWidth: 1) }
                .accessibilityLabel(prompt)
            Button(action: send) {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(inks.onDark ? HomeTheme.day.ink : Color.white)
                    .frame(width: 46, height: 46).background(inks.onDark ? Color.white : HomeTheme.day.button, in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!ready)
            .opacity(ready ? 1 : 0.5)
            .accessibilityLabel(label)
        }
    }

    private func send() {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        onSend(words)
    }
}

/// A drink: how many, and how much each.
struct OrbiDrinkTools: View {
    let model: OrbiModel
    let card: OrbiCard
    let ml: Int
    let count: Int

    var body: some View {
        VStack(spacing: 0) {
            OrbiStepper(label: String(localized: "orbi.touch.howMany", defaultValue: "How many"), value: String(count), canLess: count > 1, canMore: count < 12,
                        less: { model.amend(card.ref) { $0.count = count - 1 } }, more: { model.amend(card.ref) { $0.count = count + 1 } })
            OrbiRule()
            OrbiStepper(label: String(localized: "orbi.touch.each", defaultValue: "Each"), value: "\(ml) ml", canLess: ml > 50, canMore: ml < 1000,
                        less: { model.amend(card.ref) { $0.ml = max(30, ml - step) } }, more: { model.amend(card.ref) { $0.ml = ml + step } })
        }
    }

    private var step: Int { ml > 150 ? 50 : 10 }
}

/// A workout or a quiet moment: how long, and how hard.
struct OrbiEntryTools: View {
    let model: OrbiModel
    let card: OrbiCard
    let entry: OrbiDayEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OrbiStepper(label: String(localized: "orbi.touch.howLong", defaultValue: "How long"), value: DialWords.duration(entry.minutes), canLess: entry.minutes > 5, canMore: entry.minutes < 240,
                        less: { model.amend(card.ref) { $0.minutes = entry.minutes - 5 } }, more: { model.amend(card.ref) { $0.minutes = entry.minutes + 5 } })
            if let effort = entry.effort {
                FuelFlow(spacing: 8) {
                    ForEach([LifeTraining.Effort.easy, .medium, .hard], id: \.self) { value in
                        OrbiPill(title: DayWords.effort(value), on: effort == value) { model.amend(card.ref) { $0.effort = value.rawValue } }
                    }
                }
            }
        }
    }
}

/// Supplements or actions ticked for today, each to untick.
struct OrbiTickTools: View {
    let model: OrbiModel
    let card: OrbiCard
    let names: [String]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(names, id: \.self) { name in
                HStack {
                    Text(name).font(FATypography.sans(16, relativeTo: .body)).frame(maxWidth: .infinity, alignment: .leading)
                    OrbiRemove(name: name) { model.untick(card, name: name) }
                }
                OrbiRule()
            }
            OrbiOfferError(model: model, key: card.ref)
        }
    }
}

/// The foods that came in, each to take out again.
struct OrbiStockTools: View {
    let model: OrbiModel
    let card: OrbiCard
    let foods: [String]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(foods, id: \.self) { food in
                HStack {
                    Text(food).font(FATypography.sans(16, relativeTo: .body)).frame(maxWidth: .infinity, alignment: .leading)
                    OrbiRemove(name: food) { model.dropStock(card.ref, name: food) }
                }
                OrbiRule()
            }
            OrbiOfferError(model: model, key: card.ref)
        }
    }
}

struct OrbiRemove: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus.circle").font(.system(size: 18)).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "orbi.touch.remove", defaultValue: "Remove \(name)"))
    }
}

/// Dates that wait for a yes: until when, and how many come.
struct OrbiDaysTools: View {
    let model: OrbiModel
    let card: OrbiCard
    let days: OrbiDays

    private func with(to: String? = nil, people: Int? = nil) -> OrbiResult {
        .days(OrbiDays(kind: days.kind, from: days.from, to: to ?? days.to, at: days.at, people: people ?? days.people))
    }

    var body: some View {
        VStack(spacing: 0) {
            OrbiStepper(label: String(localized: "orbi.touch.until", defaultValue: "Until"), value: PlanLogic.dayHeading(for: days.to), canLess: days.to > days.from,
                        canMore: days.dates.count < OrbiDays.most, less: { move(-1) }, more: { move(1) })
            if let people = days.people {
                OrbiRule()
                OrbiStepper(label: String(localized: "orbi.touch.howMany", defaultValue: "How many"), value: String(people), canLess: people > 1, canMore: people < 30,
                            less: { model.adjust(card.ref, with(people: people - 1)) }, more: { model.adjust(card.ref, with(people: people + 1)) })
            }
        }
    }

    private func move(_ by: Int) {
        if let to = PlanDates.adding(by, to: days.to) { model.adjust(card.ref, with(to: to)) }
    }
}

/// An amount paid, before it is noted.
struct OrbiSpentTools: View {
    let model: OrbiModel
    let card: OrbiCard
    let spent: OrbiSpent

    var body: some View {
        OrbiStepper(label: String(localized: "orbi.touch.amount", defaultValue: "Amount"), value: Kitchen.paid(spent.chf), canLess: spent.chf > 1,
                    less: { set(spent.chf - 1) }, more: { set(spent.chf + 1) })
    }

    private func set(_ chf: Double) { model.adjust(card.ref, .spent(OrbiSpent(chf: max(0.5, chf), label: spent.label))) }
}
