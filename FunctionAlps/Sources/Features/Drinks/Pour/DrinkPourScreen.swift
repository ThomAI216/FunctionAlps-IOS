import SwiftUI

/// The drinks screen (owner, 2026-12-24, approved mockup "Une boisson, on la fait glisser"): one large drink. Left and right is another drink, up and
/// down is how much of it; the ground takes its colours. Under it what it does for the body's water, the day so far, and "Add", as often as one
/// likes. It covers the whole screen, because a sheet would take the finger that pulls the level down.
struct DrinkPourScreen: View {
    @State private var model: DrinkPourModel
    @State private var pictures = DrinkPictures()
    /// Along the shelf; between two drinks while a finger slides or a drink lands.
    @State private var position: Double
    @State private var pull: Pull?
    @State private var listing = false
    @State private var done = 0
    @State private var asksName = false
    @State private var written = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// What a finger does, decided by its first points.
    private struct Pull {
        enum Way { case across, level }
        let way: Way
        /// The shelf's place or the level it started from.
        let start: Double
    }

    init(service: DrinksService, day: String, via: DrinkDraft.Via = .app, editing: Drink? = nil, first: DrinkFavourite? = nil) {
        let model = DrinkPourModel(service: service, day: day, via: via, editing: editing, first: first)
        _model = State(initialValue: model)
        _position = State(initialValue: Double(model.index))
    }

    var body: some View {
        whole
            .foregroundStyle(Color.white)
            .background { DrinkGround(position: position, colours: ground) }
            .preferredColorScheme(.dark)
            .accessibilityAction(.escape) { dismiss() }
            .sheet(isPresented: $listing) { list }
            .sensoryFeedback(.selection, trigger: model.clicks)
            .sensoryFeedback(.impact(weight: .light), trigger: model.index)
            .sensoryFeedback(.success, trigger: done)
            .onChange(of: wanted, initial: true) { _, files in pictures.want(files) }
            .task {
                await begin()
                #if DEBUG
                showcase()
                #endif
            }
    }

    /// The screen may open before the list has come.
    private func begin() async {
        guard model.stand != .ready else { return }
        await model.open()
        position = Double(model.index)
    }

    #if DEBUG
    private func showcase() {
        guard let scene = ShowcaseDrinks.pour else { return }
        model.show(scene.key, minute: scene.minute)
        position = Double(model.index)
        if scene.pulls { pull = Pull(way: .level, start: model.place) }
    }
    #endif

    /// With very large words the page scrolls, and the drink keeps its room.
    @ViewBuilder
    private var whole: some View {
        if model.stand != .ready {
            VStack(spacing: 0) {
                head
                Spacer(minLength: 0)
                absent
                Spacer(minLength: 0)
            }
        } else if typeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                head
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        groups
                        stage.frame(height: 260)
                        figures
                        DrinkTimeRow(model: model).padding(.horizontal, 24)
                        water
                        foot
                    }
                    .padding(.bottom, 16)
                }
            }
        } else {
            VStack(spacing: 0) {
                head
                groups
                stage.frame(minHeight: 130)
                figures
                DrinkTimeRow(model: model).padding(.horizontal, 24).frame(minHeight: 48)
                water.padding(.top, 4)
                foot.padding(.top, 14)
            }
        }
    }

    /// No list, no glass: it is being read, or it could not be.
    @ViewBuilder
    private var absent: some View {
        VStack(spacing: 14) {
            if case .failed(let message) = model.stand {
                Text(String(localized: "drinks.failed", defaultValue: "I couldn't read your drinks")).font(FATypography.display(26, relativeTo: .title2))
                    .accessibilityAddTraits(.isHeader)
                Text(message).font(FATypography.sans(16, relativeTo: .body))
                PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false, onDeep: true) { Task { await begin() } }
                    .frame(maxWidth: 200)
            } else {
                ProgressView().tint(Color.white)
                Text(String(localized: "drinks.loading", defaultValue: "Reading your drinks…")).font(FATypography.sans(16, relativeTo: .body))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 32)
    }

    // MARK: The top

    private var head: some View {
        HStack {
            Button { listing = true } label: {
                HStack(spacing: 7) {
                    Text(DrinkWords.title).font(FATypography.sans(17, relativeTo: .body))
                    Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "drinks.search.hint", defaultValue: "Search all drinks, or add one of your own"))
            .opacity(model.editing == nil ? 1 : 0)
            .disabled(model.editing != nil)
            Spacer(minLength: 12)
            Button { dismiss() } label: {
                Text(String(localized: "action.close", defaultValue: "Close")).font(FATypography.sans(17, relativeTo: .body))
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
    }

    @ViewBuilder
    private var groups: some View {
        if model.editing == nil {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(model.shelf.tabs, id: \.self) { tab in word(tab) }
                    }
                    .padding(.horizontal, 14)
                }
                .onChange(of: model.tab, initial: true) { _, tab in
                    guard let tab else { return }
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { proxy.scrollTo(tab, anchor: .center) }
                }
            }
            .frame(minHeight: 44)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func word(_ tab: DrinkTab) -> some View {
        let on = model.tab == tab
        return Button {
            model.choose(tab)
            land(jump: true)
        } label: {
            Text(DrinkWords.tab(tab)).font(FATypography.sans(16, on ? .semibold : .regular, relativeTo: .body)).opacity(on ? 1 : 0.76)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .id(tab)
    }

    private var list: some View {
        DrinkListSheet(offered: model.shelf.kinds, catalogue: model.service.catalogue) { kind in
            model.choose(found: kind)
            land(jump: true)
        } onOwn: { name in
            model.chooseOwn(name)
        }
        .offGround()
    }

    // MARK: The drink

    private var stage: some View {
        GeometryReader { geo in
            DrinkStage(position: model.own == nil ? position : Double(model.index), items: items, images: pictures.images, pulling: pull?.way == .level, sizes: sizes, ml: model.ml)
                .contentShape(Rectangle())
                // Before the page under it, where that scrolls.
                .highPriorityGesture(finger(DrinkScene(size: geo.size)))
                .animation(.easeInOut(duration: 0.25), value: pictures.images.count)
        }
        .accessibilityHidden(true)
    }

    private var look: DrinkLooks.Look? { model.look }
    private var sizes: [(ml: Int, level: Double)] { model.level.sizes.map { (ml: $0, level: model.level.place(of: $0)) } }

    /// The drink in the middle, and while the shelf slides its neighbours.
    private var items: [DrinkStageItem] {
        guard model.slides else { return look.map { [DrinkStageItem(id: model.index, look: $0, level: model.place)] } ?? [] }
        let middle = Int(position.rounded())
        return (middle - 2...middle + 2).compactMap { index in
            guard model.shelf.contains(index) else { return nil }
            let kind = model.shelf.kinds[index]
            guard let look = model.look(kind) else { return nil }
            return DrinkStageItem(id: index, look: look, level: model.place(of: kind))
        }
    }

    /// All levels of the drink in the middle, the one it stands at first, and of its neighbours only that one.
    private var wanted: [String] {
        guard model.stand == .ready, let look else { return [] }
        let first = look.nearest(model.place)?.file
        var files: [String] = [first].compactMap { $0 } + look.pictures.map(\.file).filter { $0 != first }
        guard model.slides else { return files }
        for kind in model.shelf.near(model.index, reach: 2) where kind.key != model.kind?.key {
            if let file = model.look(kind)?.nearest(model.place(of: kind))?.file { files.append(file) }
        }
        return files
    }

    private func ground(_ index: Int) -> [String] {
        guard model.own == nil, model.shelf.contains(index) else { return look?.ground ?? [] }
        return model.look(model.shelf.kinds[index])?.ground ?? []
    }

    private func finger(_ scene: DrinkScene) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                let across = abs(value.translation.width) > abs(value.translation.height)
                let begun = pull ?? Pull(way: across && model.slides ? .across : .level, start: across && model.slides ? position : model.place)
                if pull == nil { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { pull = begun } }
                switch begun.way {
                case .across:
                    let end = Double(model.shelf.kinds.count - 1)
                    position = min(end + 0.25, max(-0.25, begun.start - Double(value.translation.width / scene.stride)))
                case .level:
                    guard let look else { return }
                    model.pull(to: begun.start - Double(value.translation.height / scene.travel(look)))
                }
            }
            .onEnded { value in
                let ended = pull
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { pull = nil }
                guard ended?.way == .across else { return }
                let thrown = Double((value.translation.width - value.predictedEndTranslation.width) / scene.stride)
                model.choose(model.shelf.target(from: model.index, moved: position - Double(model.index), thrown: thrown))
                land()
            }
    }

    /// The drink that was chosen comes to the middle: along the shelf from its neighbour, at once from further away.
    private func land(jump: Bool = false) {
        let goal = Double(model.index)
        guard !reduceMotion, !jump || abs(goal - position) <= 1.5 else { position = goal; return }
        withAnimation(.spring(duration: 0.42, bounce: 0.14)) { position = goal }
    }

    private func beside(_ step: Int) {
        guard model.slides else { return }
        model.choose(model.index + step)
        land()
    }

    // MARK: Its name and amount

    private var figures: some View {
        VStack(spacing: 0) {
            Text(model.name).font(FATypography.display(34, relativeTo: .largeTitle)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                .contentTransition(.opacity)
                .padding(.horizontal, 24)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint(model.slides ? String(localized: "drinks.a11y.next", defaultValue: "Swipe up or down for another drink") : "")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: beside(1)
                    case .decrement: beside(-1)
                    @unknown default: break
                    }
                }
            FuelNumber(value: "\(model.ml)", unit: "ml", size: 56)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "drinks.howMuch", defaultValue: "How much"))
                .accessibilityValue(DrinkWords.ml(model.ml))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: model.step(up: true)
                    case .decrement: model.step(up: false)
                    @unknown default: break
                    }
                }
            HStack(spacing: 2) {
                if model.kind?.countsEspressos == true, let shots = model.servings { espressos(shots) }
                if model.canName { naming }
                if let grams = model.protein { Text(DrinkWords.protein(grams)).font(FATypography.sans(15, relativeTo: .subheadline)).padding(.horizontal, 12) }
            }
            .lineLimit(1)
            // The same room for every drink: a taller button would push the glass.
            .frame(height: typeSize.isAccessibilitySize ? nil : 32)
            .frame(minHeight: 32)
        }
    }

    /// A shot of what: the name is written, the figures stay those of a spirit.
    private var naming: some View {
        Button {
            written = model.given ?? ""
            asksName = true
        } label: {
            HStack(spacing: 6) {
                Text(DrinkWords.whichOne).font(FATypography.sans(15, relativeTo: .subheadline))
                Image(systemName: "pencil").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .alert(DrinkWords.whichOne, isPresented: $asksName) {
            TextField(String(localized: "drinks.name.example", defaultValue: "Tequila, rum…"), text: $written)
            Button(String(localized: "action.cancel", defaultValue: "Cancel"), role: .cancel) {}
            Button(String(localized: "action.ok", defaultValue: "OK")) { model.call(written) }
        }
    }

    /// The caffeine comes with the espressos, not with the water: one touch says how many are in the cup.
    private func espressos(_ shots: Double) -> some View {
        Menu {
            ForEach(1..<7, id: \.self) { count in
                Button(DrinkWords.espressos(Double(count))) { model.set(servings: Double(count)) }
            }
        } label: {
            HStack(spacing: 5) {
                Text(DrinkWords.espressos(shots)).font(FATypography.sans(15, relativeTo: .subheadline))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "drinks.espressos", defaultValue: "Espressos in it"))
        .accessibilityValue(DrinkWords.number(shots))
    }

    // MARK: The body's water, and the day

    private var water: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let state = model.hydration { HydrationLine(state: state, alcohol: model.service.showsAlcohol || model.kind?.group == .alcohol) }
            if let total = model.total {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.today ? DrinkWords.waterToday : DrinkWords.waterYesterday).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                        Text(model.facts ?? DrinkWords.empty).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.92)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    let amount = DrinkWords.exact(total)
                    FuelNumber(value: amount.value, unit: amount.unit, size: 30).fixedSize()
                        .animation(.easeInOut(duration: 0.4), value: total)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 24)
    }

    private var foot: some View {
        VStack(spacing: 0) {
            if let message = model.service.message { PlanWarning(text: message, onDeep: true).padding(.bottom, 8) }
            FuelButton(title: model.editing == nil ? String(localized: "action.add", defaultValue: "Add") : String(localized: "action.save", defaultValue: "Save"),
                       busy: model.editing != nil && model.saving, onDeep: true) { save() }
            // Its room is always there, or the drink would jump with the first "Add".
            ZStack { Color.clear; under }.frame(height: typeSize.isAccessibilitySize ? nil : 36).frame(minHeight: 36)
        }
        .padding(.horizontal, 24)
    }

    /// What was just added with the way back; for a drink that is changed, the way to take it out.
    @ViewBuilder
    private var under: some View {
        if model.editing != nil {
            quiet(String(localized: "rhythm.meals.remove", defaultValue: "Remove")) { if await model.remove() { dismiss() } }
        } else if let tally = model.tally {
            HStack(spacing: 12) {
                Text(DrinkWords.added(tally.name, tally.count)).font(FATypography.sans(15, relativeTo: .subheadline))
                    .contentTransition(.numericText())
                quiet(String(localized: "food.relog.undo", defaultValue: "Undo")) { await model.undo() }.fixedSize()
            }
        }
    }

    private func quiet(_ title: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).underline()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func save() {
        guard model.editing != nil else {
            model.add()
            done += 1
            return
        }
        Task { if await model.change() { dismiss() } }
    }
}
