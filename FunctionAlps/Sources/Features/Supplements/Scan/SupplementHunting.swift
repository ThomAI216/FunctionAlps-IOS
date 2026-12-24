import SwiftUI
import UIKit

/// The web is being searched: what happens now, in Orbi's words, and the way to go on without waiting.
struct SupplementHunting: View {
    let model: SupplementScanModel
    @State private var asksHow = false
    @Environment(\.scenePhase) private var scenePhase

    private var status: SupplementLookup.Status { model.hunt?.status ?? .queued }

    var body: some View {
        FuelScene(title: String(localized: "supp.hunt.title", defaultValue: "Looking for it"), look: SupplementLook.ground) {
            if let query = model.query {
                Text(query).font(FATypography.sans(18, .medium, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            }
            PillSearching().frame(height: 210).padding(.top, 6)
        } sheet: {
            steps
            VStack(alignment: .leading, spacing: 10) {
                if model.waitingProduct != nil {
                    FuelButton(title: String(localized: "supp.hunt.addNow", defaultValue: "Add it now, I'll complete it when I've found it"), busy: model.saving) { asksHow = true }
                }
                PlanPill(title: String(localized: "supp.hunt.stop", defaultValue: "Stop looking"), filled: false) { model.stopHunt() }
            }
        }
        .task(id: model.hunt?.id) { await model.followHunt() }
        .onAppear { model.huntIsOnScreen(true) }
        .onDisappear { model.huntIsOnScreen(false) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.huntIsOnScreen(false) } else if phase == .active { model.huntIsOnScreen(true) }
        }
        .modifier(SupplementAddWaiting(model: model, shown: $asksHow))
        .onChange(of: status, initial: true) { UIAccessibility.post(notification: .announcement, argument: SupplementWords.hunting(status)) }
    }

    private var steps: some View {
        HStack(alignment: .top, spacing: 16) {
            FAOrbMark(size: 52).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(SupplementWords.hunting(status)).font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                    .contentTransition(.opacity)
                    .fixedSize(horizontal: false, vertical: true)
                KitchenNote(String(localized: "supp.hunt.leave", defaultValue: "Often about a minute. You can leave this page, the search goes on."))
                if let since = model.huntSince {
                    // Something moves while they wait: it is not stuck.
                    TimelineView(.periodic(from: since, by: 1)) { clock in
                        Text(verbatim: Self.clock(clock.date.timeIntervalSince(since)))
                            .font(FATypography.sans(15, .medium, relativeTo: .callout)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                    }
                    .accessibilityHidden(true)
                }
                KitchenNote(String(localized: "supp.hunt.only", defaultValue: "Only the name, the brand and the barcode are searched."))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: status)
        .accessibilityElement(children: .combine)
    }

    /// "0:25"
    private static func clock(_ seconds: TimeInterval) -> String {
        let all = max(0, Int(seconds))
        return "\(all / 60):" + (all % 60 < 10 ? "0" : "") + "\(all % 60)"
    }
}

/// Nothing sure anywhere, or the web cannot be searched: what happened, and every way on.
struct SupplementNotFound: View {
    @Bindable var model: SupplementScanModel
    @Environment(\.supplementPhotos) private var photos
    @Environment(AppRouter.self) private var router
    @State private var asksHow = false

    var body: some View {
        FuelScene(title: title, look: SupplementLook.ground) {
            Text(line).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            CapsuleInstrument().frame(height: 118).padding(.top, 14)
        } sheet: {
            SupplementScanNotice(model: model)
            if model.miss == .needsName {
                name
                photo(filled: false)
            } else {
                VStack(spacing: 10) {
                    if model.waitingProduct != nil {
                        FuelButton(title: String(localized: "supp.hunt.addNow", defaultValue: "Add it now, I'll complete it when I've found it"), busy: model.saving) { asksHow = true }
                    }
                    if model.needsConsent {
                        FuelButton(title: String(localized: "consents.heading", defaultValue: "Your consents")) { router.push(.consents) }
                    }
                    photo(filled: model.waitingProduct == nil && !model.needsConsent)
                    if let known = model.edit?.product.name {
                        PlanPill(title: String(localized: "supp.miss.keep", defaultValue: "Back to \(known)"), filled: false) { model.backToProduct() }
                    }
                }
                name
            }
            PlanPill(title: String(localized: "supp.scan.restart", defaultValue: "Start again"), filled: false) { model.again() }
        }
        .modifier(SupplementAddWaiting(model: model, shown: $asksHow))
        .onAppear { UIAccessibility.post(notification: .announcement, argument: title) }
        .onChange(of: model.isFoundAfterAll, initial: true) { _, found in if found { model.resumeKept() } }
    }

    @ViewBuilder
    private func photo(filled: Bool) -> some View {
        let title = String(localized: "supp.scan.back", defaultValue: "Photograph the composition")
        if filled { FuelButton(title: title) { photos.camera() } } else { PlanPill(title: title, filled: false) { photos.camera() } }
    }

    private var name: some View {
        SupplementNameField(model: model, title: String(localized: "supp.miss.name", defaultValue: "Its name"))
    }

    private var title: String {
        switch model.miss {
        case .needsName: String(localized: "supp.miss.needsName", defaultValue: "What is it called?")
        case .tooLong: String(localized: "supp.miss.tooLong", defaultValue: "Still looking")
        case .off, .limit, .failed: String(localized: "supp.miss.noSearch", defaultValue: "No search right now")
        case .unknown, nil: String(localized: "supp.miss.unknown", defaultValue: "I couldn't find it")
        }
    }

    private var line: String {
        switch model.miss {
        case .needsName: String(localized: "supp.miss.needsName.line", defaultValue: "I can't tell its name from the label. Type it, and I'll look for it.")
        case .tooLong: String(localized: "supp.miss.tooLong.line", defaultValue: "It takes longer than usual. Add it now, and I'll complete it when I've found it.")
        case .off: SupplementWords.problem(SupplementSearchError.off)
        case .limit: SupplementWords.problem(FoodLifeError.dailyLimit)
        case .failed(let message): message
        case .unknown, nil: String(localized: "supp.miss.unknown.line", defaultValue: "Photograph its composition and I'll read it, or add it by its name.")
        }
    }
}

/// How they take what is still being looked for. The search does not change the page while the sheet is open.
private struct SupplementAddWaiting: ViewModifier {
    let model: SupplementScanModel
    @Binding var shown: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: shown) { _, open in if open { model.holdsHunt = true } }
            .sheet(isPresented: $shown, onDismiss: {
                // Added first: an answer that came meanwhile does not flash up in between.
                model.showAdded()
                model.holdsHunt = false
            }) {
                if let product = model.waitingProduct {
                    SupplementIntakeSheet(product: product, intake: SupplementIntake()) { await model.addWaiting($0) }
                }
            }
    }
}
