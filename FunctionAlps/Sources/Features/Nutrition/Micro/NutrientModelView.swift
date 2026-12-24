import SwiftUI

/// A nutrient's own model, still, complete and centred in the frame it is given: on a row, beside a name. Decorative: the words say it.
struct NutrientModelView: View {
    let nutrientKey: String
    let ink: NutrientInk
    /// No bond longer than this, so that the small ones keep to the scale of the others.
    var longest: CGFloat = 17

    var body: some View {
        let drawing = NutrientStructures.drawing(for: nutrientKey), ink = ink, longest = longest
        Canvas { context, size in
            var context = context
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let lean = NutrientModel.lean(drawing, in: size)
            NutrientModel(drawing, in: size, longest: longest, lean: lean).draw(ink, in: context)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The top of a nutrient's page: its model, large and alive. It draws itself in, then turns a little from side to side, its atoms
/// trembling; an element's electrons go round. Still and complete with Reduce Motion.
struct LivingNutrient: View {
    let nutrientKey: String
    let look: FuelGround.Look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = NutrientStage()

    var body: some View {
        let drawing = NutrientStructures.drawing(for: nutrientKey), ink = NutrientInk.white(on: look)
        GeometryReader { geo in
            let size = geo.size, lean = NutrientModel.lean(drawing, in: geo.size)
            LivingClock(interval: 1.0 / 24.0, keeps: true) { time in
                let moment = stage.moment(time, still: reduceMotion)
                Canvas { context, _ in
                    var context = context
                    context.translateBy(x: size.width / 2, y: size.height / 2)
                    let model = NutrientModel(drawing, in: size, longest: 52, lean: lean, pose: Self.pose(moment))
                    model.draw(ink, time: moment.time, drawn: Self.drawn(moment), in: context)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func pose(_ moment: NutrientStage.Moment) -> NutrientPose {
        guard !moment.complete else { return .still }
        return NutrientPose(turn: 0.5 * sin(moment.time * 0.42), time: moment.time, trembles: true)
    }

    private static func drawn(_ moment: NutrientStage.Moment) -> Double {
        guard !moment.complete else { return 1 }
        let x: Double = min(1, max(0, (moment.time - 0.15) / 1.6))
        return x * x * (3 - 2 * x)
    }
}

/// Which molecule of several stands for a number that counts them together: "Drawn here: oleic acid".
struct NutrientDrawnAs: View {
    let nutrientKey: String

    var body: some View {
        if let name = NutrientStandInNames.name(nutrientKey) {
            Text(String(localized: "nutrient.drawnAs", defaultValue: "Drawn here: \(name)"))
                .font(FATypography.sans(14, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

enum NutrientStandInNames {
    /// Nil for a nutrient that is drawn as itself.
    static func name(_ key: String) -> String? {
        NutrientStructures.standsFor[NutrientStructures.databaseKey(key)].flatMap(molecule)
    }

    static func molecule(_ key: String) -> String? {
        switch key {
        case "retinol_mcg": String(localized: "molecule.retinol", defaultValue: "retinol")
        case "vitamin_d3_mcg": String(localized: "molecule.d3", defaultValue: "vitamin D3")
        case "folic_acid_mcg": String(localized: "molecule.folicAcid", defaultValue: "folic acid")
        case "sfa_16_0_g": String(localized: "molecule.palmitic", defaultValue: "palmitic acid")
        case "mufa_18_1_g": String(localized: "molecule.oleic", defaultValue: "oleic acid")
        case "la_g": String(localized: "molecule.linoleic", defaultValue: "linoleic acid")
        case "ala_g": String(localized: "molecule.linolenic", defaultValue: "alpha-linolenic acid")
        case "elaidic_acid": String(localized: "molecule.elaidic", defaultValue: "elaidic acid")
        case "rumenic_acid": String(localized: "molecule.rumenic", defaultValue: "rumenic acid")
        case "epa_g": "EPA"
        case "sitosterol": String(localized: "molecule.sitosterol", defaultValue: "beta-sitosterol")
        case "sucrose_g": String(localized: "molecule.sucrose", defaultValue: "sucrose")
        case "sorbitol": String(localized: "molecule.sorbitol", defaultValue: "sorbitol")
        case "citric_acid": String(localized: "molecule.citric", defaultValue: "citric acid")
        case "cellulose": String(localized: "molecule.cellulose", defaultValue: "cellulose, two links of its chain")
        case "pectin": String(localized: "molecule.pectin", defaultValue: "pectin, two links of its chain")
        case "lutein_mcg": String(localized: "molecule.lutein", defaultValue: "lutein")
        default: nil
        }
    }
}
