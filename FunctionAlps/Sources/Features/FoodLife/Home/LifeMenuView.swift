import PhotosUI
import SwiftUI

/// A restaurant menu, photographed: which dishes fit the day, in words, and "I had this" when it was eaten.
struct LifeMenuView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: LifeMenuModel?

    var body: some View {
        ZStack {
            if let model { MenuPage(model: model) } else { HomeTheme.day.sheetTop.ignoresSafeArea() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model == nil else { return }
            let fresh = LifeMenuModel(service: dependencies.foodLife, auth: dependencies.auth)
            model = fresh
            #if DEBUG
            if Showcase.screen == .nutritionPage { await fresh.showSample() }
            #endif
        }
    }
}

private struct MenuPage: View {
    @Bindable var model: LifeMenuModel
    @State private var capture = MealCaptureCoordinator()

    var body: some View {
        FuelScene(title: title, look: .kcal) {
            hero
        } sheet: {
            sheet
        }
        .mealCaptureHost(capture) {}
        .modifier(MenuPickers(model: model))
    }

    private var scan: MenuScan? {
        guard case .read(let scan) = model.phase else { return nil }
        return scan
    }

    private var dishes: [MenuScan.Dish] { scan?.dishes ?? [] }
    /// No food to avoid is known: an allergy may simply not have been told to us.
    private var nothingNoted: Bool { scan?.nothingNoted == true }

    private var title: String {
        switch model.phase {
        case .ask, .problem: return String(localized: "menu.title", defaultValue: "Eating out?")
        case .reading: return String(localized: "menu.reading", defaultValue: "Reading the menu")
        case .read:
            let count = MenuWords.fitting(dishes).count
            switch count {
            case 0: return String(localized: "menu.fits.none", defaultValue: "Here is the menu")
            case 1: return String(localized: "menu.fits.one", defaultValue: "One that fits your day")
            default: return String(localized: "menu.fits.many", defaultValue: "\(count) that fit your day")
            }
        }
    }

    @ViewBuilder
    private var hero: some View {
        switch model.phase {
        case .ask, .problem:
            Text(String(localized: "menu.line", defaultValue: "Show me the menu, and I tell you what fits your day."))
                .font(FATypography.sans(17, relativeTo: .body))
            MenuPaper(dishes: [], photo: model.photo, reading: false).padding(.top, 18)
        case .reading:
            MenuPaper(dishes: [], photo: model.photo, reading: true).padding(.top, 18)
        case .read:
            MenuPaper(dishes: dishes, photo: nil, reading: false).padding(.top, 18)
        }
    }

    @ViewBuilder
    private var sheet: some View {
        switch model.phase {
        case .ask:
            pickers
        case .reading:
            KitchenNote(String(localized: "menu.reading.line", defaultValue: "A few seconds."))
        case .problem(let problem):
            MenuProblem(problem: problem) { Task { await model.scan() } }
            if problem == .unreadable { pickers }
        case .read:
            answer
        }
    }

    private var pickers: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelButton(title: String(localized: "food.photo.camera", defaultValue: "Take a photo")) { model.openCamera() }
            PlanPill(title: String(localized: "food.photo.library", defaultValue: "Choose from library"), filled: false) { model.showLibrary = true }
            if model.cameraOff { FoodCameraOffPane() }
            Text(String(localized: "menu.privacy", defaultValue: "The photo is read once and never kept."))
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
        }
    }

    // MARK: The answer

    @ViewBuilder
    private var answer: some View {
        let fitting = MenuWords.fitting(dishes)
        let others = MenuWords.others(dishes)
        let toAsk = MenuWords.toAsk(dishes)
        if nothingNoted {
            Text(String(localized: "menu.allergy", defaultValue: "Tell the restaurant about any allergy. We know of none for you."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        if fitting.isEmpty {
            KitchenNote(String(localized: "menu.none.line", defaultValue: "Nothing stands out for today, and that is fine. One meal does not change your week."))
        } else {
            rows(fitting, large: true)
        }
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(String(localized: "menu.others", defaultValue: "Also on the menu"))
                // Said only when what the member avoids is known and none of these seems to hold it.
                if !nothingNoted { KitchenNote(String(localized: "menu.others.line", defaultValue: "Fancy one of these? Then have it, and enjoy it.")) }
                rows(others, large: false)
            }
        }
        if !toAsk.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(String(localized: "menu.ask", defaultValue: "Ask the kitchen first"))
                rows(toAsk, large: false)
            }
        }
        if let dish = dishes.first(where: { $0.id == model.chosen }) {
            FuelButton(title: String(localized: "menu.had", defaultValue: "I had this")) {
                capture.begin(MealCaptureInput(description: dish.name, source: .text))
            }
        }
        PlanPill(title: String(localized: "menu.again", defaultValue: "Another menu"), filled: false) { model.startAgain() }
    }

    private func rows(_ list: [MenuScan.Dish], large: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { index, dish in
                MenuDishRow(dish: dish, large: large, on: model.chosen == dish.id) { model.chosen = dish.id }
                if index < list.count - 1 { PlanHairline() }
            }
        }
    }
}

/// The camera, the library, and what comes back from them.
private struct MenuPickers: ViewModifier {
    @Bindable var model: LifeMenuModel

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $model.showCamera, onDismiss: { Task { await model.cameraClosed() } }) {
                CameraPicker(onImage: { model.took($0) }, onCancel: {}).ignoresSafeArea()
            }
            .photosPicker(isPresented: $model.showLibrary, selection: $model.libraryItem, matching: .images)
            .onChange(of: model.libraryItem) { _, item in
                guard item != nil else { return }
                Task { await model.picked() }
            }
    }
}

/// A dish of the menu: chosen by a tap. What it does for the day is said in words.
private struct MenuDishRow: View {
    let dish: MenuScan.Dish
    let large: Bool
    let on: Bool
    let onChoose: () -> Void

    var body: some View {
        Button(action: onChoose) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    if dish.fit == .best {
                        Text(String(localized: "menu.best", defaultValue: "Best for today")).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                    }
                    Text(dish.name).font(large ? FATypography.display(24, relativeTo: .title2) : FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    if let line { Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2) }
                    if dish.avoid {
                        PlanWarning(text: String(localized: "menu.avoid", defaultValue: "It may hold something you avoid"))
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                KitchenTick(on: on).padding(.top, 2)
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var line: String? {
        let parts: [String] = [MenuWords.line(dish), dish.price].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Why there is no answer, and the one thing to do about it.
private struct MenuProblem: View {
    let problem: LifeMenuModel.Problem
    let retry: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            KitchenNote(message)
            switch problem {
            case .consent: PlanPill(title: String(localized: "consents.heading", defaultValue: "Your consents")) { router.push(.consents) }
            case .aiOff: PlanPill(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner")) { router.push(.messages) }
            case .failed: PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), action: retry)
            case .dailyLimit, .unreadable: EmptyView()
            }
        }
    }

    private var message: String {
        switch problem {
        case .consent: String(localized: "menu.consent", defaultValue: "To read a menu for you, I need your agreement to the processing of your health data. You can give it in your consents.")
        case .aiOff: String(localized: "menu.aiOff", defaultValue: "AI is turned off for your account, so I can't read menus. Your practitioner can help you turn it back on.")
        case .dailyLimit: String(localized: "menu.limit", defaultValue: "That is all the menus I can read today. Come back tomorrow.")
        case .unreadable: String(localized: "menu.unreadable", defaultValue: "I can't read that one. Hold the phone flat over the page, with some light.")
        case .failed(let text): text
        }
    }
}
