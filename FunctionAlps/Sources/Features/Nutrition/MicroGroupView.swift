import SwiftUI

/// The vitamins, the minerals or the fatty acids by the catalogue's key: the one family page, as every other family has it.
struct MicroGroupView: View {
    let groupKey: String

    var body: some View { NutrientFamilyView(pageKey: groupKey) }
}
