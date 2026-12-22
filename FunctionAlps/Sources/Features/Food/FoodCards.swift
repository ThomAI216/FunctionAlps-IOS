import SwiftUI

// Pieces the food screens share: the food palette, the dictation card, the meal macro lines,
// the reaction line and the re-log toast. The Food tab's own cards are in the Food*.swift files beside this one.

// MARK: - Palette

enum FoodPalette {
    /// Light-theme tokens (`lib/theme/palette.ts`): hairline, muted text, soft fill, accent soft.
    static let hairline = Color(hex: 0x1A1A16, opacity: 0.08)
    static let muted = FAColor.stone
    static let surfaceSoft = Color.white.opacity(0.45)
    static let accentSoft = Color(hex: 0x4A8A5C, opacity: 0.14)
}

// MARK: - Dictation

/// The voice button, the field, the extracted list and the primary action, on one card.
struct DictationCard: View {
    @Bindable var model: MealDictationModel
    let analyseTitle: String
    var busy = false
    let onAnalyse: () -> Void
    @FocusState private var focused: Bool
    @State private var pulse = false

    var body: some View {
        let dictation = model.dictation
        VStack(alignment: .leading, spacing: 0) {
            Button { dictation.toggle() } label: {
                HStack(spacing: 8) {
                    if dictation.transcribing {
                        ProgressView().tint(.white).scaleEffect(0.8)
                    } else {
                        Image(systemName: dictation.listening ? "stop.fill" : "mic").font(.system(size: 14, weight: .semibold))
                    }
                    Text(dictation.transcribing
                         ? String(localized: "food.voice.transcribing", defaultValue: "Writing it down…")
                         : dictation.listening
                         ? String(localized: "food.voice.listening", defaultValue: "Listening… tap when you're done")
                         : String(localized: "food.voice.cta", defaultValue: "Describe by voice"))
                        .font(FATypography.sans(13, .bold, relativeTo: .subheadline))
                }
                .foregroundStyle(dictation.listening || dictation.transcribing ? Color.white : FAColor.forestSoft)
                .opacity(dictation.listening && pulse ? 0.55 : 1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(dictation.listening || dictation.transcribing ? FAColor.forestSoft : FoodPalette.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(FAColor.forestSoft, lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .disabled(dictation.transcribing || busy)
            .onChange(of: dictation.listening) { _, on in
                if on { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true } } else { withAnimation(.default) { pulse = false } }
            }

            if let error = dictation.error ?? model.errorMessage {
                Text(error)
                    .font(FATypography.sans(12, .semibold, relativeTo: .caption))
                    .foregroundStyle(Color(hex: 0xC0453A))
                    .padding(.top, 8)
            }

            TextField(
                String(localized: "food.describe.placeholder", defaultValue: "or type · e.g. grilled chicken, sweet potato, salad"),
                text: $model.description,
                axis: .vertical
            )
            .lineLimit(2...6)
            .font(FATypography.sans(15, relativeTo: .body))
            .foregroundStyle(FAColor.ink)
            .focused($focused)
            .disabled(busy)
            .onChange(of: model.description) { _, _ in model.typedChanged() }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 52, alignment: .top)
            .background(FoodPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(FoodPalette.hairline, lineWidth: 1) }
            .padding(.top, 10)

            DictationResults(model: model, analyseTitle: analyseTitle, busy: busy) {
                focused = false
                onAnalyse()
            }
        }
    }
}

/// What was understood from the words: the items, their questions and the button. Shared with the describe sheet.
struct DictationResults: View {
    @Bindable var model: MealDictationModel
    let analyseTitle: String
    var busy = false
    let onAnalyse: () -> Void

    var body: some View {
        let dictation = model.dictation
        VStack(alignment: .leading, spacing: 0) {
            // Listing (only before the first items land — the list survives re-extraction).
            if model.extracting, !model.hasItems {
                HStack(spacing: 10) {
                    ProgressView().tint(FAColor.forestSoft).scaleEffect(0.8)
                    Text(String(localized: "food.describe.listing", defaultValue: "Listing your ingredients…")).font(FATypography.sans(12.5, .bold, relativeTo: .caption)).foregroundStyle(FAColor.forestSoft)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FoodPalette.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(FAColor.forestSoft, lineWidth: 1) }
                .padding(.top, 10)
            }

            let fallback = model.describedLines
            if !dictation.listening, !dictation.transcribing, model.hasItems || (!fallback.isEmpty && !model.extracting) {
                VStack(alignment: .leading, spacing: 0) {
                    if model.hasItems {
                        HStack {
                            if model.extracting { ProgressView().tint(FAColor.forestSoft).scaleEffect(0.7) }
                            Spacer()
                            Button { model.reset() } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(FoodPalette.muted) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(String(localized: "action.dismiss", defaultValue: "Dismiss"))
                        }
                        .padding(.bottom, 6)
                        // The editable rows + the amber questions — the SAME list the capture screen shows.
                        PreprocessItemList(model: model)
                    } else {
                        Text(fallback.prefix(2).joined(separator: " + "))
                            .font(FATypography.sans(13, .bold, relativeTo: .subheadline))
                            .foregroundStyle(FAColor.ink)
                            .lineLimit(1)
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(fallback, id: \.self) { item in
                                Text("• \(item)").font(FATypography.sans(11.5, relativeTo: .caption)).foregroundStyle(FoodPalette.muted)
                            }
                        }
                        .padding(.top, 6)
                    }
                    Button(action: onAnalyse) {
                        HStack(spacing: 8) {
                            if busy { ProgressView().tint(FAColor.charcoal).scaleEffect(0.8) } else { Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)) }
                            Text(analyseTitle).font(FATypography.sans(13.5, .bold, relativeTo: .subheadline))
                        }
                        .foregroundStyle(FAColor.charcoal)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(FAColor.forestSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canAnalyse || busy)
                    .opacity(model.canAnalyse && !busy ? 1 : 0.5)
                    .padding(.top, 10)
                    if model.blocked {
                        Text(String(localized: "food.clarify.blocked", defaultValue: "Answer the question above first · or keep it as is."))
                            .font(FATypography.sans(10.5, relativeTo: .caption2)).foregroundStyle(FoodPalette.muted).padding(.top, 6)
                    }
                }
                .padding(12)
                .background(model.hasItems ? FoodPalette.accentSoft : FoodPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(model.hasItems ? FAColor.forestSoft : FoodPalette.hairline, lineWidth: 1) }
                .padding(.top, 10)
                .animation(.easeInOut(duration: 0.2), value: model.items.map(\.id))
            }
        }
    }
}

/// The store-bound binding of `EditableItemList`: the live voice/typing extraction loop.
struct PreprocessItemList: View {
    @Bindable var model: MealDictationModel

    var body: some View {
        let locale = ConsentLogic.locale()
        let flagged = Set(model.clarifications.map(\.itemIndex))
        EditableItemList(
            items: model.items.enumerated().map { i, item in
                EditableRow(id: i, name: item.name, grams: Double(item.estimatedG), note: item.volumeMeasure.flatMap { $0.isEmpty ? nil : $0 }, flagged: flagged.contains(i))
            },
            questions: model.clarifications.map { c in
                RowQuestion(
                    id: c.id, itemIndex: c.itemIndex, question: c.question,
                    // `label` is repaired into the member's language; `value` is the model's ORIGINAL string.
                    options: c.options.map { RowQuestion.Option(label: ClarificationLogic.localiseQuantityOption($0, locale: locale), value: $0) },
                    onPick: { model.resolveClarification(c, option: $0) },
                    onDismiss: { model.dismissClarification(c) }
                )
            },
            onRename: { model.rename($0, to: $1) },
            onGrams: { model.setGrams($0, $1) },
            onRemove: { model.remove($0) },
            onAdd: { model.add($0) }
        )
    }
}

// MARK: - Meal lines

/// The four figures of a macro line, rounded for reading.
private struct MacroFigures {
    let kcal: Int, protein: Int, carbs: Int, fat: Int

    init(kcal: Double?, protein: Double?, carbs: Double?, fat: Double?) {
        self.kcal = Int((kcal ?? 0).rounded())
        self.protein = Int((protein ?? 0).rounded())
        self.carbs = Int((carbs ?? 0).rounded())
        self.fat = Int((fat ?? 0).rounded())
    }

    var spoken: String {
        String(localized: "macros.a11y", defaultValue: "\(kcal) kilocalories, protein \(protein) grams, carbs \(carbs) grams, fat \(fat) grams")
    }
}

/// `420 kcal · P 18 C 60 F 12` in the locked macro palette (meal detail, result page).
struct MacroLine: View {
    let kcal: Double?
    let protein: Double?
    let carbs: Double?
    let fat: Double?

    var body: some View {
        let figures = MacroFigures(kcal: kcal, protein: protein, carbs: carbs, fat: fat)
        // One step at a time: as a single sum, newer compilers give up on it.
        let energy: Text = Text(Format.kcal(kcal ?? 0)).foregroundColor(FAColor.accent).bold()
        let dot: Text = Text("  ·  ").foregroundColor(FAColor.inkMuted)
        let gap: Text = Text("   ").foregroundColor(FAColor.inkMuted)
        let p: Text = Text("P \(figures.protein)").foregroundColor(FAColor.protein).bold()
        let c: Text = Text("C \(figures.carbs)").foregroundColor(FAColor.carbs).bold()
        let f: Text = Text("F \(figures.fat)").foregroundColor(FuelTint.fat.deep).bold()
        let start: Text = energy + dot + p
        let line: Text = start + gap + c
        let whole: Text = line + gap + f
        whole
            .font(FATypography.caption)
            .accessibilityLabel(figures.spoken)
    }
}

/// `420 kcal  ·  P 18  C 60  F 12` in the food kit's tints, for a meal card on a light pane.
/// Meal detail and the result page keep `MacroLine` (the locked macro palette).
struct LogMacroLine: View {
    let kcal: Double?
    let protein: Double?
    let carbs: Double?
    let fat: Double?

    var body: some View {
        let figures = MacroFigures(kcal: kcal, protein: protein, carbs: carbs, fat: fat)
        let bold = FATypography.sans(11, .bold, relativeTo: .caption)
        let plain = FATypography.sans(11, relativeTo: .caption)
        let energy: Text = Text("\(figures.kcal) kcal").font(bold).foregroundColor(FuelTint.kcal.deep)
        let dot: Text = Text("  ·  ").font(plain).foregroundColor(FoodPalette.muted)
        let gap: Text = Text("  ").font(plain)
        let p: Text = Text("P \(figures.protein)").font(bold).foregroundColor(FuelTint.protein.deep)
        let c: Text = Text("C \(figures.carbs)").font(bold).foregroundColor(FuelTint.carbs.deep)
        let f: Text = Text("F \(figures.fat)").font(bold).foregroundColor(FuelTint.fat.deep)
        let start: Text = energy + dot + p
        let line: Text = start + gap + c
        let whole: Text = line + gap + f
        whole.accessibilityLabel(figures.spoken)
    }
}

/// The "how it felt" line: sentiment dot + word + top flags; un-rated meals show the hint.
struct MealReactionLine: View {
    let reaction: MealReaction?
    var size: CGFloat = 10.5

    var body: some View {
        if let reaction, let sentiment = reaction.sentiment {
            let tone: Color = sentiment == .good ? Color(hex: 0x4A8A5C) : sentiment == .watch ? Color(hex: 0xC99A3B) : Color(hex: 0xC0453A)
            let word = sentiment == .good
                ? String(localized: "meal.felt.good", defaultValue: "Sat well")
                : sentiment == .watch ? String(localized: "meal.felt.watch", defaultValue: "A bit off") : String(localized: "meal.felt.bad", defaultValue: "Rough")
            let labels = reaction.flagLabels()
            HStack(spacing: 5) {
                Circle().fill(tone).frame(width: 6, height: 6)
                Text(word).font(FATypography.sans(size, .semibold, relativeTo: .caption2)).foregroundStyle(tone)
                if !labels.isEmpty {
                    Text("· " + labels.joined(separator: ", ")).font(FATypography.sans(size, relativeTo: .caption2)).foregroundStyle(FoodPalette.muted)
                }
            }
            .lineLimit(1)
        } else {
            Text(String(localized: "meal.felt.unrated", defaultValue: "How did it feel?"))
                .font(FATypography.sans(size, relativeTo: .caption2))
                .foregroundStyle(FoodPalette.muted)
        }
    }
}

// MARK: - RelogToast

/// "{name} logged · NNN kcal added to today" with Adjust / Undo, pinned above the tab bar.
struct RelogToast: View {
    let name: String
    let kcal: Double?
    let onAdjust: () -> Void
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(FAColor.forestSoft)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(FAColor.charcoal)
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "food.relog.logged", defaultValue: "\(name) logged"))
                    .font(FATypography.sans(12.5, .semibold, relativeTo: .caption))
                    .foregroundStyle(Color(hex: 0xF4F1EA))
                    .lineLimit(1)
                if let kcal {
                    Text(String(localized: "food.relog.added", defaultValue: "\(Int(kcal.rounded())) kcal added to today"))
                        .font(FATypography.sans(10, relativeTo: .caption2))
                        .foregroundStyle(Color(hex: 0xF4F1EA, opacity: 0.6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onAdjust) {
                Text(String(localized: "food.relog.adjust", defaultValue: "Adjust"))
                    .font(FATypography.sans(12, .bold, relativeTo: .caption))
                    .foregroundStyle(FAColor.forestSoft)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(hex: 0x4A8A5C, opacity: 0.5), lineWidth: 1) }
            }
            .buttonStyle(.plain)
            Button(action: onUndo) {
                Text(String(localized: "food.relog.undo", defaultValue: "Undo"))
                    .font(FATypography.sans(12, .bold, relativeTo: .caption))
                    .foregroundStyle(Color(hex: 0xF4F1EA))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(hex: 0xF4F1EA, opacity: 0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: 460)
        .background(Color(hex: 0x1A1A16, opacity: 0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
