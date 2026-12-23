import SwiftUI

/// The targets page: the daily calories and their split on top, then goal, calories, macros and fibre, the rhythm of eating and
/// training, meals and snacks, "About you" and the way in to each macro's page. Local until Validate; the DB trigger owns the
/// stored targets.
struct NutritionTargetsView: View {
    /// The card to open on (`TargetsAnchor`), when the member came to adjust one thing.
    var focus: String? = nil
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionTargetsModel()
    @State private var focused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ready: Bool { model.loaded && model.hasBodyData }
    private var barShows: Bool { ready && (model.dirty || model.saved || model.saveError != nil) }

    var body: some View {
        ScrollViewReader { proxy in
            FuelScene(title: String(localized: "targets.page", defaultValue: "My targets"), look: .targets,
                      bottom: barShows ? FASpacing.navBarClearance + 104 : FASpacing.navBarClearance) {
                if ready { TargetsHero(model: model) } else if model.loaded { setupPrompt }
            } sheet: {
                if !model.loaded {
                    FALoadingState().padding(.top, 40)
                } else if model.hasBodyData {
                    panes
                }
            }
            .task(id: ready) { await goToFocus(proxy) }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: FuelSceneAnchor.bottom, on: .nutritionTargetsBottom, anchor: .bottom) }
            #endif
        }
        .overlay(alignment: .bottom) {
            if barShows { bar }
        }
        .task { await model.load(dependencies) }
    }

    @ViewBuilder
    private var panes: some View {
        TargetsGoalPane(model: model)
        TargetsCaloriePane(model: model).id(TargetsAnchor.id("kcal"))
        TargetsMacroCards(model: model)
        TargetsRhythmCard(saved: model.saved)
        TargetsMealsPane(model: model)
        TargetsAboutPane(model: model)
        TargetsLearnCards()
    }

    /// Once, after the push has settled and the cards exist.
    private func goToFocus(_ proxy: ScrollViewProxy) async {
        guard ready, !focused, let focus else { return }
        focused = true
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) { proxy.scrollTo(TargetsAnchor.id(focus), anchor: UnitPoint(x: 0.5, y: 0.2)) }
    }

    /// Without body data there is nothing to size the targets from: the baseline editor collects it.
    private var setupPrompt: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "targets.setup.title", defaultValue: "Start with your baseline")).font(FATypography.display(25, relativeTo: .title2))
            Text(String(localized: "targets.setup.body", defaultValue: "Your height, weight, age and activity level give the energy estimate every target is built on. Add them once; you can tune everything here afterwards."))
                .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4)
            FuelButton(title: String(localized: "targets.setup.cta", defaultValue: "Set up my baseline"), onDeep: true) { router.push(.baseline) }
                .padding(.top, 8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 10)
    }

    // MARK: Validate

    /// Above the tab bar while something is not saved, so it is in reach wherever the member stopped.
    private var bar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error = model.saveError { LifeNoticeLine(text: error, caution: true) }
            if model.dirty {
                HStack(spacing: 12) {
                    Text(String(localized: "targets.dirty", defaultValue: "Changes are local. Validate to save them."))
                        .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    validateButton
                }
            } else if model.saved {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(HomeTheme.day.green)
                        .accessibilityHidden(true)
                    Text(String(localized: "targets.validated", defaultValue: "Your changes have been validated."))
                        .font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HomeTheme.day.sheetTop, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 18, y: 6)
        .padding(.horizontal, 16)
        .padding(.bottom, FASpacing.navBarClearance - 16)
    }

    private var validateButton: some View {
        Button { Task { await model.validate(dependencies) } } label: {
            Text(model.saving ? String(localized: "targets.saving", defaultValue: "Saving…") : String(localized: "targets.validate", defaultValue: "Validate"))
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.white)
                .padding(.horizontal, 20).frame(minHeight: 48)
                .background(HomeTheme.day.button, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.saving)
    }
}
