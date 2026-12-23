import SwiftUI

/// Last night: its hours, Home's wave, the two handles, how it compares with the member's own nights, and how rested they feel.
struct CheckinSleepCard: View {
    let model: CheckinPageModel
    let paint: CheckinPaint
    @Binding var open: Bool

    private var night: (bed: String, wake: String) { model.shownNight }
    private var told: Bool { model.nightIsTold }
    private var step: Int? { model.sheet.step(.sleep) }
    private var hours: Double { model.sheet.hours ?? Double(SleepSpecials.windowMinutes(bed: night.bed, wake: night.wake) ?? 0) / 60 }
    /// The night's length colours the card too, and stands for the whole until the member says how rested they feel.
    private var score: Double? {
        if let step { return SignalPalette.nightScore(Double(step), hours: told ? hours : nil) }
        return told ? SignalPalette.nightScore(7, hours: hours) : nil
    }
    private var ink: CheckinCardInk { CheckinCardInk(kind: .sleep, waiting: score == nil, dark: paint.dark, paint: paint) }

    var body: some View {
        CheckinCardShell(kind: .sleep, score: score, heard: model.heard.contains(.sleep), dark: paint.dark, paint: paint) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    CheckinCardName(kind: .sleep, heard: model.heard.contains(.sleep))
                    Spacer(minLength: 8)
                    if let recorded = model.recorded {
                        let source = WearableVendor.sourceName(recorded.sourceId)
                        Text(recorded.clockIsGuessed ? String(localized: "sleep.recorded.guessed", defaultValue: "From \(source) · read in this timezone · check the times")
                             : String(localized: "sleep.recorded.from", defaultValue: "From \(source)")).multilineTextAlignment(.trailing).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(ink.soft)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: told ? SignalText.average(hours) : "–").font(FATypography.sans(42, relativeTo: .largeTitle)).monospacedDigit().tracking(-1.5)
                    if told { Text(verbatim: "h").font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(ink.soft) }
                    Spacer(minLength: 8)
                    Text(verbatim: "\(night.bed) – \(night.wake)").font(FATypography.sans(20, relativeTo: .title3)).monospacedDigit().foregroundStyle(told ? ink.main : ink.soft)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 6)
                SignalInstrument(kind: .sleep, score: score ?? 7, hours: hours, wide: true, waiting: score == nil, dark: paint.dark).frame(height: 84)
                NightSlider(bed: night.bed, wake: night.wake, told: told, ink: ink) { bed, wake in model.edit { $0.setNight(bed: bed, wake: wake) } }
                comparison
                refreshed.padding(.top, 14)
                CheckinMore(model: model, kind: .sleep, ink: ink, open: $open)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var comparison: some View {
        let shift = model.nightShift
        if shift != nil || model.yesterdayNight != nil {
            HStack(alignment: .center, spacing: 10) {
                if let shift {
                    Text(shift <= NightRange.regularWithin ? String(localized: "checkin.night.regular", defaultValue: "Regular, close to your usual nights")
                         : String(localized: "checkin.night.shift", defaultValue: "\(shift) min away from your usual night"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(ink.soft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if let last = model.yesterdayNight {
                    CheckinPill(label: String(localized: "checkin.night.same", defaultValue: "Same as yesterday"), on: model.isSameAsYesterday, ink: ink) {
                        model.edit { $0.setNight(bed: last.bed, wake: last.wake) }
                    }
                    .layoutPriority(1)
                }
            }
            .padding(.top, 6)
        }
    }

    private var refreshed: some View {
        let word = step.map { SignalText.word(.sleep, $0) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "slider.refreshed", defaultValue: "Refreshed")).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ink.soft)
                Spacer(minLength: 8)
                Text(verbatim: step.map { "\($0) · \(word ?? "")" } ?? "–").font(FATypography.sans(14, .semibold, relativeTo: .callout)).monospacedDigit()
            }
            CheckinSlider(label: String(localized: "slider.refreshed", defaultValue: "Refreshed"), value: step, spoken: step.map { "\($0), \(word ?? "")" } ?? "", ink: ink) { model.set(.sleep, $0) }
        }
    }
}
