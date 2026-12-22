import SwiftUI

/// The targets page: the daily calories and their split on top, then goal, calories, macros, meals and snacks,
/// "About you" and the three macro explainers. Local until Validate; the DB trigger owns the stored targets.
struct NutritionTargetsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionTargetsModel()

    var body: some View {
        VStack(spacing: 0) {
            FuelHeader(title: String(localized: "targets.title", defaultValue: "Macros & Nutrition"))
            if !model.loaded {
                FALoadingState().padding(.top, 60)
                Spacer()
            } else if !model.hasBodyData {
                setupPrompt
                Spacer()
            } else {
                banner
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        panes
                            .id("showcase.targetsEnd")
                    }
                    #if DEBUG
                    .task { await Showcase.scroll(proxy, to: "showcase.targetsEnd", on: .nutritionTargetsBottom, anchor: .bottom) }
                    #endif
                }
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.load(dependencies) }
    }

    private var panes: some View {
        VStack(alignment: .leading, spacing: 14) {
            TargetsHeroCard(model: model)
            TargetsGoalPane(model: model)
            TargetsCaloriePane(model: model)
            TargetsMacroPanes(model: model)
            TargetsMealsPane(model: model)
            TargetsAboutPane(model: model)
            education
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, FASpacing.navBarClearance)
    }

    private var education: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelSectionTitle(String(localized: "targets.edu.title", defaultValue: "Understanding the 3 macros"))
                .padding(.top, 10)
            VStack(spacing: 0) {
                ForEach(MacroEducation.entries) { entry in
                    if entry.key != MacroEducation.entries.first?.key { PaneDivider() }
                    FuelDisclosure(title: entry.title, subtitle: entry.tagline) {
                        MacroEducationRows(entry: entry, tint: FuelTint(macroKey: entry.key))
                            .padding(.leading, 12)
                    }
                }
            }
            .padding(.vertical, -8)
            .fuelPane()
        }
    }

    /// Without body data there is nothing to size the targets from: the baseline editor collects it.
    private var setupPrompt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "targets.setup.title", defaultValue: "Start with your baseline"))
                .font(FATypography.sans(22, .semibold, relativeTo: .title2))
            Text(String(localized: "targets.setup.body", defaultValue: "Your height, weight, age and activity level give the energy estimate every target is built on. Add them once; you can tune everything here afterwards."))
                .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.8)).lineSpacing(4)
            Button { router.push(.baseline) } label: {
                Text(String(localized: "targets.setup.cta", defaultValue: "Set up my baseline"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(FAColor.charcoal)
                    .frame(maxWidth: .infinity, minHeight: 48).background(Color.white, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fuelDeep(.kcal)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var banner: some View {
        if model.saved {
            HStack(spacing: 10) {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(HomeTheme.day.green)
                    .accessibilityHidden(true)
                Text(String(localized: "targets.validated", defaultValue: "Your changes have been validated."))
                    .font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
            }
            .fuelPane(radius: 20, padding: 14)
            .padding(.horizontal, 20).padding(.bottom, 8)
        } else if model.dirty {
            HStack(spacing: 12) {
                Text(String(localized: "targets.dirty", defaultValue: "Changes are local. Validate to save them."))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                validateButton
            }
            .fuelPane(radius: 20, padding: 12)
            .padding(.horizontal, 20).padding(.bottom, 8)
        }
        if let error = model.saveError {
            Text(error).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(ProfilePalette.red)
                .padding(.horizontal, 22).padding(.bottom, 8)
        }
    }

    private var validateButton: some View {
        Button { Task { await model.validate(dependencies) } } label: {
            Text(model.saving ? String(localized: "targets.saving", defaultValue: "Saving…") : String(localized: "targets.validate", defaultValue: "Validate"))
                .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.white)
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background(HomeTheme.day.button, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.saving)
    }
}
