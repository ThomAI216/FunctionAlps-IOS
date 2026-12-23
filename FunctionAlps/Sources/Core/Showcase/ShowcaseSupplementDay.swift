#if DEBUG
import SwiftUI

/// Sample supplements on the wheel, for the screenshots. Every time is invented for the drawing: none is a fact about a product
/// or a compound, and none may be copied into the bank.
enum ShowcaseSupplementDay {
    static func day(checking: Bool) -> SupplementDay {
        let caffeine = SupplementEffect(kind: .felt, peaks: 45, ends: 300, endsFloor: true, label: "Caffeine", words: nil)
        let builds = SupplementEffect(kind: .builds)
        func item(_ id: String, _ name: String, _ moment: SupplementMoment, _ at: String, _ ticked: Bool, _ effect: SupplementEffect?) -> SupplementTaken {
            SupplementTaken(supplementId: id, name: name, moment: moment, at: at, ticked: ticked, effect: checking ? nil : effect)
        }
        return SupplementDay(day: ShowcaseData.day(0), taken: [
            item("own:showcase-caffeine", "Caffeine", .morning, "08:00", true, caffeine),
            item("showcase-supp-vitd", "Vitamin D3", .morning, "08:10", true, builds),
            item("showcase-supp-omega", "Omega-3", .noon, "12:30", true, builds),
            item("own:showcase-creatine", "Creatine", .evening, "18:15", false, builds),
            item(ShowcaseData.supplementPageId, "Magnesium glycinate", .bedtime, "22:00", false, builds),
        ])
    }
}

extension ShowcaseBackend {
    func supplementDay(_ day: String?) async throws -> SupplementDay {
        // Nothing approved is what every member sees first: a scene of its own.
        ShowcaseTrack.isOn ? SupplementDay(day: ShowcaseData.day(0), taken: []) : ShowcaseSupplementDay.day(checking: Showcase.nutritionPage == "checking")
    }
}

/// The card alone on a page, for its scene: the page it lives on opens at the pill.
struct ShowcaseSupplementWheel: View {
    var body: some View {
        ScrollView(showsIndicators: false) {
            SupplementWheelCard(chosen: Showcase.nutritionPage == "caffeine" ? "own:showcase-caffeine.morning" : nil)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
    }
}
#endif
