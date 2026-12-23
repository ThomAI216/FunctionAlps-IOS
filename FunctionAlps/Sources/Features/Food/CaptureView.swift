import SwiftUI

/// Full-screen capture flow: the reading screen (`AnalysingView`) hands off to the meal page (`MealResultPage`) the moment the food is
/// identified, on one screen.
struct CaptureView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    let request: CaptureRequest
    let onFinish: () -> Void
    /// The meal is validated: "Bon appétit" fills the screen for a moment, then Home (owner, 2026-11-10).
    @State private var farewell: BonAppetit.Phrase?
    @State private var model: CaptureViewModel?
    /// "Separate meals": the next queued photo is captured while the member reads this one, so "Next meal" is
    /// instant (the Expo queue prefetch). Never cancelled with the screen — its row is real and the server owns it.
    @State private var prefetched: CaptureViewModel?

    var body: some View {
        NavigationStack {
            ZStack {
                if let model {
                    if model.showsResult {
                        MealResultPage(model: model, onFinish: bonAppetit, onNext: model.request.nextPosition == nil ? nil : { next() })
                            .transition(.opacity)
                    } else {
                        AnalysingView(model: model, onFinish: close)
                            .transition(.opacity)
                    }
                }
            }
            .overlay {
                if let farewell {
                    BonAppetitView(phrase: farewell) {
                        close()
                        router.tab = .home
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: model?.showsResult ?? false)
            .animation(.easeInOut(duration: 0.3), value: farewell)
            .fuelSheet()
            .toolbar(.hidden, for: .navigationBar)
        }
        .task {
            if model == nil {
                let m = CaptureViewModel(request: request, meals: dependencies.meals, members: dependencies.members)
                model = m
                m.start()
            }
        }
        // Deliberately no onDisappear teardown: SwiftUI can send one while the cover is still on screen (a cover
        // raised as another presentation goes away), and cancelling there killed the capture before its row
        // existed. Every way out of this screen goes through `close()`.
        .onChange(of: model?.status) { _, status in
            // One upload at a time: the next photo starts once this one's is over (the pipeline is identifying).
            guard let model, prefetched == nil, model.mealId != nil, let next = model.request.advanced(),
                  let status, status != .queued else { return }
            let p = CaptureViewModel(request: next, meals: dependencies.meals, members: dependencies.members)
            prefetched = p
            p.start()
        }
        .onChange(of: model?.mealId) { _, id in
            // The row exists: its 2.5 h "how do you feel?" is scheduled now (first meal = the moment to ask for permission).
            guard let id else { return }
            let notifications = dependencies.notifications
            Task { await notifications.askIfNeeded(); await notifications.mealLogged(id: id, at: Date()) }
        }
    }

    /// The meal page is done with (validated, kept as is, or the queue stopped): the phrase, then home.
    private func bonAppetit() {
        guard farewell == nil else { return }
        farewell = BonAppetit.next()
    }

    /// The member leaves: edits saved, the watch stopped. A capture whose row exists runs to its end anyway.
    private func close() {
        model?.cancel()
        prefetched?.release()
        onFinish()
    }

    /// The next queued meal takes over the same cover — its capture is usually already in flight.
    private func next() {
        guard let current = model, let request = current.request.advanced() else { return }
        current.cancel()
        let following: CaptureViewModel
        if let p = prefetched {
            following = p
        } else {
            following = CaptureViewModel(request: request, meals: dependencies.meals, members: dependencies.members)
            following.start()
        }
        prefetched = nil
        model = following
    }
}

// MARK: - Shared with the meal detail

/// Same thresholds and wording as the Expo app's `legacyVerdict` (72 / 55).
enum MealVerdict {
    static func digestion(_ v: Int) -> String {
        v >= 72 ? String(localized: "verdict.digestion.high", defaultValue: "Fibre-rich, with good plant variety.")
            : v >= 55 ? String(localized: "verdict.digestion.mid", defaultValue: "Some fibre and plant variety · one more plant would lift it.")
            : String(localized: "verdict.digestion.low", defaultValue: "Little fibre or plant variety in this meal.")
    }
    static func inflammation(_ v: Int) -> String {
        v >= 72 ? String(localized: "verdict.inflammation.high", defaultValue: "Fat here comes mostly from whole-food sources.")
            : v >= 55 ? String(localized: "verdict.inflammation.mid", defaultValue: "A mixed picture of fat sources.")
            : String(localized: "verdict.inflammation.low", defaultValue: "Fat here comes mostly from processed or refined sources.")
    }
    static func glycemic(_ v: Int) -> String {
        v >= 72 ? String(localized: "verdict.glycemic.high", defaultValue: "Carbohydrate arrives largely with its fibre intact.")
            : v >= 55 ? String(localized: "verdict.glycemic.mid", defaultValue: "A mix of intact and refined carbohydrate.")
            : String(localized: "verdict.glycemic.low", defaultValue: "Carbohydrate here is mostly refined or sweetened.")
    }
}

struct ScoreRing: View {
    let value: Int
    let label: String
    let color: Color
    let verdict: String
    var compact = false

    var body: some View {
        if compact {
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(100, value))) / 100)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(value)")
                    .font(FATypography.sans(9, .bold, relativeTo: .caption2))
                    .foregroundStyle(FAColor.ink)
            }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
        } else {
            VStack(spacing: 6) {
                ScoreWheel(value: value, color: color, size: 64)
                Text(label).font(FATypography.label).foregroundStyle(FAColor.ink)
                Text(verdict).font(FATypography.caption).foregroundStyle(FAColor.inkSecondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(label): \(value) out of 100. \(verdict)")
        }
    }
}
