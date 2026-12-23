import SwiftUI

/// Today's nutrients: every family afloat, the score, the one big card with all of them, then what is worth a look.
struct MicronutrientsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()

    private var ready: Bool { model.loaded && !(model.errorMessage != nil && model.meals.isEmpty) }

    var body: some View {
        let day = MicroDay(meals: model.todayMeals, sex: model.sex)
        FuelScene(title: MicroWords.hubTitle, look: .micros) {
            hero(day)
        } sheet: {
            MicroGate(model: model, retry: { Task { await model.load(dependencies) } }) {
                VStack(alignment: .leading, spacing: 28) {
                    ExplainSpot(.micros)
                    NutrientsPlace(load: model.dayNutrients, top: .omegas, retry: { await model.loadNutrients(dependencies) }) { router.push($0) }
                    MicroWorthALook(readings: day.worthALook)
                    CoachLink(topic: nil)
                }
            }
        }
        .task { await model.load(dependencies) }
        .task { await model.loadNutrients(dependencies) }
    }

    // MARK: Hero

    private func hero(_ day: MicroDay) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                MoleculeDrift(cast: .everything, zone: 264)
                if ready { number(day) }
            }
            // The number's room is kept while the meals are read, so the sheet does not jump.
            .frame(minHeight: 380, alignment: .top)
            if ready, let overall = day.overall {
                FuelInstrument(kind: .dots, value: Double(overall.percent) / 100).frame(height: 48)
                Text(String(localized: "micros.basedOn", defaultValue: "based on \(overall.included) of \(overall.total) nutrients"))
                    .font(FATypography.sans(15, relativeTo: .subheadline))
            }
        }
    }

    private func number(_ day: MicroDay) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let overall = day.overall {
                MicroNumber(value: "\(overall.percent)", unit: MicroWords.of100, size: 88, unitSize: 20)
            } else {
                Text(MicroWords.noData).font(.system(size: 48, weight: .light))
            }
            Spacer(minLength: 4)
            if day.mealCount > 0 {
                Text(MicroWords.afterMeals(day.mealCount)).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// What is under 70 % of its target so far, lowest first: three rows, the others on demand.
private struct MicroWorthALook: View {
    let readings: [MicroReading]
    @State private var showsAll = false

    var body: some View {
        if !readings.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(String(localized: "micros.gaps.title", defaultValue: "Worth a look today"))
                ForEach(showsAll ? readings : Array(readings.prefix(3))) { row($0) }
                if readings.count > 3 { moreButton(hidden: readings.count - 3) }
                MicroCaption(String(localized: "micros.gaps.note", defaultValue: "◆ These gaps are summarized in your weekly report, so you and your practitioner can track them over time."))
            }
        }
    }

    private func row(_ reading: MicroReading) -> some View {
        NavigationLink(value: Route.microNutrient(reading.nutrient.key)) {
            HStack(spacing: 14) {
                MicroMark(reading: reading).frame(width: 72, height: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reading.nutrient.shortName).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(soFar(reading)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func soFar(_ reading: MicroReading) -> String {
        let percent = reading.percent ?? 0
        return String(localized: "micros.soFar", defaultValue: "\(percent)% so far, \(reading.amountOfTarget ?? "")")
    }

    private func moreButton(hidden: Int) -> some View {
        let label = showsAll
            ? String(localized: "micros.gaps.less", defaultValue: "Show less")
            : String(localized: "micros.more", defaultValue: "+\(hidden) more")
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) { showsAll.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(label).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                Image(systemName: showsAll ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(HomeTheme.day.green)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
