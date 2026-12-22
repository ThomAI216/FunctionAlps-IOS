import SwiftUI

// The pieces the life pages share, on top of the food kit.

/// A question page of the approved boards: Orbi and the question on the cream, no colour behind.
struct OrbiAskPage<Content: View>: View {
    let title: String
    let subtitle: String
    /// "1 of 4", when the page is a step.
    var progress: String? = nil
    /// Nil leaves the page.
    var onBack: (() -> Void)? = nil
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 14) {
                        bar
                        question
                        Text(subtitle).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).foregroundStyle(HomeTheme.day.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    content
                    Color.clear.frame(height: 1).id(FuelSceneAnchor.bottom)
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, FASpacing.navBarClearance)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            #if DEBUG
            .task { await Showcase.scrollScene(proxy) }
            #endif
        }
        .foregroundStyle(HomeTheme.day.ink)
        .background(alignment: .top) { glow }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
    }

    private var bar: some View {
        HStack {
            Button {
                if let onBack { onBack() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            Spacer()
            if let progress {
                Text(progress).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
        }
    }

    private var question: some View {
        HStack(spacing: 14) {
            FAOrbMark(size: 92).accessibilityHidden(true)
            Text(title).font(FATypography.display(32, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var glow: some View {
        EllipticalGradient(colors: [Color(hex: 0x78BEA0, opacity: 0.32), Color(hex: 0x78BEA0, opacity: 0)], center: .center)
            .frame(height: 420)
            .offset(y: -40)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// While the member's week is read, or when it could not be.
struct LifePhaseView: View {
    let phase: LifeEditModel.Phase
    let retry: () -> Void

    var body: some View {
        switch phase {
        case .loading: FALoadingState().padding(.vertical, 40)
        case .failed(let message):
            FAErrorState(title: String(localized: "lifeWords.loadFailed", defaultValue: "Couldn't load your week"), message: message, retry: retry)
                .padding(.vertical, 24)
        case .ready: EmptyView()
        }
    }
}

/// The page's save: the button, "Saved" once it is, and what went wrong with the draft kept.
struct LifeSaveBar: View {
    let title: String
    let model: LifeEditModel
    var after: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let error = model.saveError {
                LifeNoticeLine(text: error, caution: true)
            }
            if model.canSave || model.saving {
                FuelButton(title: title, busy: model.saving) {
                    Task { if await model.save() { after?() } }
                }
            } else if model.justSaved {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).accessibilityHidden(true)
                    Text(String(localized: "checkin.save.saved", defaultValue: "Saved")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                }
                .foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 56)
                .accessibilityElement(children: .combine)
            }
        }
        .sensoryFeedback(.success, trigger: model.saves)
    }
}

/// A line of news: a small dot and words, never colour alone.
struct LifeNoticeLine: View {
    let text: String
    var caution = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(caution ? FAColor.warning : HomeTheme.day.green).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(text).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).foregroundStyle(HomeTheme.day.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The quiet line under a value the member has not confirmed.
struct LifeSourceLine: View {
    let text: String?
    var onDeep = false

    var body: some View {
        if let text {
            Text(text).font(FATypography.sans(14, relativeTo: .subheadline))
                .foregroundStyle(onDeep ? Color.white.opacity(0.85) : HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The coming week could not be worked out: the page keeps its last figures and offers another try.
struct LifePreviewFailed: View {
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LifeNoticeLine(text: String(localized: "lifeWords.previewFailed", defaultValue: "I couldn't work out your day just now. Your changes are still here."), caution: true)
            Button(action: retry) {
                Text(String(localized: "action.retry", defaultValue: "Try again")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(HomeTheme.day.green)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// A slider on a colour ground with its two ends written under it.
struct LifeSlider: View {
    let label: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    /// The value in words, for VoiceOver.
    let spoken: String
    let low: String
    let high: String
    /// A usual zone, lit softly behind the line.
    var zone: ClosedRange<Double>? = nil
    let onChange: (Double) -> Void

    /// The slider writes back what it already shows: only a real step counts.
    private func moved(_ next: Double) { if abs(next - value) >= step / 2 { onChange(next) } }

    private func share(_ v: Double) -> CGFloat { CGFloat((v - range.lowerBound) / (range.upperBound - range.lowerBound)) }

    var body: some View {
        VStack(spacing: 2) {
            Slider(value: Binding(get: { min(range.upperBound, max(range.lowerBound, value)) }, set: { moved($0) }), in: range, step: step)
                .tint(.white)
                .frame(minHeight: 44)
                .background { zoneBand }
                .accessibilityLabel(label)
                .accessibilityValue(spoken)
            HStack {
                Text(low)
                Spacer()
                Text(high)
            }
            .font(FATypography.sans(13, relativeTo: .footnote))
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var zoneBand: some View {
        if let zone {
            GeometryReader { geo in
                // The knob's centre travels between half a knob from each end.
                let room: CGFloat = max(0, geo.size.width - 28)
                let start: CGFloat = share(zone.lowerBound)
                Capsule().fill(Color.white.opacity(0.28))
                    .frame(width: room * (share(zone.upperBound) - start), height: 16)
                    .position(x: 14 + room * (start + share(zone.upperBound)) / 2, y: geo.size.height / 2)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The week as seven tall pills.
struct WeekdayStrip: View {
    /// Filled days.
    let on: Set<Int>
    var onDeep = false
    /// VoiceOver: what a filled day means ("training").
    var meaning: String = ""
    let action: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...7, id: \.self) { weekday in
                pill(weekday)
            }
        }
    }

    private func pill(_ weekday: Int) -> some View {
        let filled = on.contains(weekday)
        return Button { action(weekday) } label: {
            Text(RhythmWords.weekdayLetter(weekday)).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                .foregroundStyle(ink(filled))
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(ground(filled), in: Capsule())
                .overlay { Capsule().strokeBorder(onDeep ? Color.white.opacity(0.35) : HomeTheme.day.green.opacity(filled ? 0 : 0.22), lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DayWords.weekday(weekday))
        .accessibilityValue(filled ? meaning : "")
        .accessibilityAddTraits(filled ? .isSelected : [])
    }

    private func ink(_ filled: Bool) -> Color {
        if onDeep { return filled ? HomeTheme.day.ink : .white }
        return filled ? .white : HomeTheme.day.ink
    }

    private func ground(_ filled: Bool) -> Color {
        if onDeep { return filled ? .white : Color.white.opacity(0.12) }
        return filled ? HomeTheme.day.button : Color.white.opacity(0.75)
    }
}

/// A name, a quiet line, and what changes it on the right. Under each other when the text is large.
struct LifeSettingRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let control: Control
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let detail {
                    Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .frame(minHeight: 48)
    }
}

/// A big thin time or number, then what it is.
struct LifeFigureRow: View {
    let figure: String
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(figure).font(.system(size: 34, weight: .light)).tracking(-1).monospacedDigit().contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 96, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(FATypography.sans(17, relativeTo: .body))
                if let detail {
                    Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(HomeTheme.day.ink)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}

/// A row that leads to another page.
struct LifeLinkRow: View {
    let symbol: String
    let title: String
    let detail: String
    let route: Route
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.push(route) } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(HomeTheme.day.green)
                    .frame(width: 44, height: 44)
                    .background(HomeTheme.day.green.opacity(0.1), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
            }
            .padding(.vertical, 7)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
