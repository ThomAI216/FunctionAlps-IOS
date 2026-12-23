import SwiftUI

// One nutrient inside an open band: its own drawing at the left, its name, its amount, and — only where the database
// sends one — its share of the published reference. An amount that is missing says "No data": it is never drawn as a
// zero and never as a shortfall. Everything is white on the group's own colour.

struct NutrientBandLine: View {
    let line: NutrientPayload.Line

    var body: some View {
        NavigationLink(value: Route.microNutrient(line.key)) {
            content
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(NutrientWords.spoken(line))
        .accessibilityAddTraits(.isButton)
    }

    private var content: some View {
        HStack(spacing: 12) {
            NutrientGlyph(nutrientKey: line.key)
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(line.name)
                    .font(FATypography.sans(14))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if let note = NutrientWords.note(line) {
                    Text(note)
                        .font(FATypography.sans(10.5))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.vertical, 9)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var trailing: some View {
        if line.noData {
            Text(String(localized: "micros.noData", defaultValue: "No data"))
                .font(FATypography.sans(12))
                .foregroundStyle(.white.opacity(0.85))
        } else {
            HStack(spacing: 10) {
                Text(NutrientWords.amount(line))
                    .font(FATypography.sans(13, .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                if let percent = line.percent {
                    HStack(spacing: 7) {
                        MicroWhiteBar(fraction: Double(percent) / 100)
                            .frame(width: 44)
                        Text(verbatim: "\(percent)%")
                            .font(FATypography.sans(12))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .frame(width: 42, alignment: .trailing)
                    }
                }
            }
        }
    }
}

/// The words a nutrient line uses, in one place: the amount, the note the database sends with a reference, and what
/// VoiceOver reads. No status, no judgement — the figures and what they are figures of.
enum NutrientWords {
    static func amount(_ line: NutrientPayload.Line) -> String {
        guard let amount = line.amount else { return String(localized: "micros.noData", defaultValue: "No data") }
        return NutrientAmount.text(amount, unit: line.unit)
    }

    /// What this line is a percentage of, and the warnings the reference carries (niacin's equivalents, an age band).
    /// A line with no reference has nothing to explain here: its amount stands alone.
    static func note(_ line: NutrientPayload.Line) -> String? {
        var parts: [String] = []
        if line.isPartial {
            parts.append(String(localized: "meal.nutrients.partial", defaultValue: "Partial"))
        }
        if line.missingFromFoodData {
            parts.append(String(localized: "meal.nutrients.notInFoodData",
                                defaultValue: "The food data rarely carries this one"))
        }
        if let note = line.reference?.note, !note.isEmpty {
            parts.append(note)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "Vitamin C, 48.2 mg, 51 % of the reference intake" — the same facts the line shows, in order.
    static func spoken(_ line: NutrientPayload.Line) -> String {
        if line.noData {
            return "\(line.name), \(String(localized: "micros.noData", defaultValue: "No data"))"
        }
        var said = "\(line.name), \(amount(line))"
        if let percent = line.percent {
            said += ", " + String(localized: "meal.nutrients.ofReference", defaultValue: "\(percent)% of daily reference")
        }
        if let note = note(line) { said += ", " + note }
        return said
    }

    /// The kind of reference, in the words of the set that published it.
    static func referenceKind(_ reference: NutrientPayload.Reference) -> String {
        switch reference.kind {
        case "PRI", "RDA":
            String(localized: "nutrient.reference.pri", defaultValue: "Enough for almost everyone")
        case "AI":
            String(localized: "nutrient.reference.ai", defaultValue: "An intake observed to be enough")
        case "AR":
            String(localized: "nutrient.reference.ar", defaultValue: "Half of this group needs less than this")
        case "SAI":
            String(localized: "nutrient.reference.sai", defaultValue: "Safe and adequate, not a target to reach")
        case "RI":
            String(localized: "nutrient.reference.ri", defaultValue: "A share of a day's energy")
        case "average":
            String(localized: "nutrient.reference.average", defaultValue: "A measured intake, not a recommendation")
        default:
            reference.kind
        }
    }
}
