#if DEBUG
import SwiftUI
import UIKit

/// `-FAShowcase food-cutouts` — the rows of a meal page with each food cut out of the photo, the two
/// fallbacks beside them, and a meal that was typed instead of photographed. Debug builds only, no
/// network: the plate is the one bundled with the app and the boxes are measured off it.
struct FoodCutoutShowcaseView: View {
    private let photo = FAMedia.image("plate-demo", ext: "jpg")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                section(
                    title: "Chickpea, quinoa and avocado bowl",
                    note: "Each food cut out of your own photo",
                    rows: ShowcaseCutout.photographed,
                    photo: photo
                )
                section(
                    title: "Flat white and a croissant",
                    note: "Told to Orbi, no photo",
                    rows: ShowcaseCutout.spoken,
                    photo: nil
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 36)
        }
        .background(FAColor.warm.ignoresSafeArea())
    }

    private func section(title: String, note: String, rows: [ShowcaseCutout.Row], photo: UIImage?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(FATypography.display(27, relativeTo: .title)).foregroundStyle(FAColor.charcoal)
                Text(note).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(FAColor.stone)
            }
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    FoodCutoutShowcaseRow(row: row, photo: photo)
                }
            }
        }
    }
}

/// One food's row: the mark, the name, the three macros in their own colours, the energy and the portion.
struct FoodCutoutShowcaseRow: View {
    let row: ShowcaseCutout.Row
    let photo: UIImage?

    private var level: FoodMarkLevel {
        FoodCutout.level(hasPhoto: photo != nil, box: row.item.box, lift: nil)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if photo == nil {
                FoodGroupBar(name: row.item.name)
            } else {
                FoodMarkView(name: row.item.name, box: row.item.box, photo: photo, cacheKey: row.id)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(row.item.name)
                    .font(FATypography.sans(photo == nil ? 18 : 16.5, relativeTo: .body))
                    .foregroundStyle(FAColor.charcoal)
                macros
            }
            Spacer(minLength: 10)
            VStack(alignment: .trailing, spacing: 3) {
                energy
                Text(row.portion).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(FAColor.stone)
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 68)
        .accessibilityElement(children: .combine)
        .accessibilityHint(level.spokenNote ?? "")
    }

    private var macros: some View {
        HStack(spacing: 11) {
            macro("Protein", row.item.proteinG, FAColor.protein)
            macro("Carbs", row.item.carbsG, FAColor.carbs)
            macro("Fats", row.item.fatG, FAColor.fat)
        }
    }

    private func macro(_ label: String, _ grams: Double?, _ color: Color) -> some View {
        Text("\(label) \(Int((grams ?? 0).rounded()))")
            .font(FATypography.sans(13, relativeTo: .footnote))
            .foregroundStyle(color)
    }

    private var energy: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text("\(Int((row.item.kcal ?? 0).rounded()))").font(FATypography.sans(16.5, relativeTo: .body))
            Text("kcal").font(FATypography.sans(13, relativeTo: .footnote))
        }
        .foregroundStyle(FAColor.charcoal)
    }
}
#endif
