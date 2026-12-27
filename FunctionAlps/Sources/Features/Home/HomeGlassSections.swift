import SwiftUI

// The top of Home in the deeper glass (owner, 2026-12-19): the member's pill, the greeting, the next training session when
// one is prescribed for today, the six metric tiles, then the two wide cards (tell us about your day · log a meal).
// Views only: the numbers come from `HomeTiles` (Core/Home) through `HomeViewModel.tiles`; navigation is the app's own
// (`Route`), exactly as the cards these replace.

private let glassSecondary = Color(hex: 0x4F5A54)

// MARK: - Profile pill

/// Initials disc, "Good evening, Marie", and the Foundation Track's day while the member is on it. No fake controls.
struct HomeProfilePill: View {
    let name: String
    let salutation: String
    /// "Day N of M" while on the Foundation Track; nil otherwise.
    let trackLine: String?

    private var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }

    private var initials: String {
        let parts = name.split(separator: " ").filter { !$0.isEmpty }
        let letters = [parts.first, parts.count > 1 ? parts.last : nil].compactMap { $0?.first }
        return String(letters).uppercased()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(initials)
                .font(FATypography.sans(16, .semibold, relativeTo: .headline))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(FAColor.forest, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "home.glass.greeting", defaultValue: "\(salutation), \(firstName)"))
                    .font(FATypography.sans(16, .semibold, relativeTo: .headline))
                    .foregroundStyle(FAColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if let trackLine {
                    Text(trackLine)
                        .font(FATypography.sans(12, relativeTo: .caption))
                        .foregroundStyle(glassSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .faDeepGlass(cornerRadius: 28)
        .accessibilityElement(children: .combine)
    }
}

/// "Your day, at a glance" in DM Serif Display.
struct HomeGlassHeading: View {
    var body: some View {
        Text(String(localized: "home.glass.title", defaultValue: "Your day, at a glance"))
            .font(FATypography.display(30, relativeTo: .largeTitle))
            .foregroundStyle(FAColor.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Tiles

/// The six metric tiles, two to a row. Each opens where that data lives today.
struct HomeTilesGrid: View {
    let tiles: [HomeTile]
    /// The check-in of the moment (what the old check-in square opened).
    let checkinSlot: MomentSlot
    /// A supplement due today, for the supplements tile; nil opens the care plan instead.
    let supplementId: String?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(tiles) { tile in
                NavigationLink(value: route(for: tile.kind)) {
                    GlassMetricTile(tile: tile)
                }
                .buttonStyle(.plain)
                .accessibilityHint(hint(for: tile.kind))
            }
        }
    }

    private func route(for kind: HomeTile.Kind) -> Route {
        switch kind {
        case .energy, .digestion: .checkin(checkinSlot)
        case .sleep, .steps: .health
        case .actions: .carePlan
        case .supplements: supplementId.map { .supplement($0) } ?? .carePlan
        }
    }

    private func hint(for kind: HomeTile.Kind) -> String {
        switch kind {
        case .energy, .digestion: String(localized: "home.glass.hint.checkin", defaultValue: "Opens your daily check-in")
        case .sleep, .steps: String(localized: "home.glass.hint.health", defaultValue: "Opens your Apple Health page")
        case .actions: String(localized: "home.glass.hint.plan", defaultValue: "Opens your plan")
        case .supplements: String(localized: "home.glass.hint.supplements", defaultValue: "Opens your supplements")
        }
    }
}

// MARK: - Wide cards

/// "Tell us about your day": the whole card opens the daily check-in.
struct HomeStoryCard: View {
    let slot: MomentSlot

    var body: some View {
        NavigationLink(value: Route.checkin(slot)) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "home.glass.story.title", defaultValue: "Tell us about your day"))
                        .font(FATypography.sans(17, .semibold, relativeTo: .headline))
                        .foregroundStyle(FAColor.ink)
                    Text(String(localized: "home.glass.story.subtitle", defaultValue: "Talk or type, we fill in the rest"))
                        .font(FATypography.sans(13, relativeTo: .footnote))
                        .foregroundStyle(glassSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "mic.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(HomeTheme.day.button, in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .faDeepGlass(cornerRadius: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "home.glass.hint.checkin", defaultValue: "Opens your daily check-in"))
    }
}

/// "Log a meal": today's real totals under the title; opens meal capture.
struct HomeMealCard: View {
    let today: TodaySnapshot
    let onTap: () -> Void

    private var subline: String {
        guard !today.meals.isEmpty else {
            return String(localized: "home.glass.meal.empty", defaultValue: "Nothing logged yet today")
        }
        let kcal = Int(today.totalCalories.rounded()), protein = Int(today.totalProteinG.rounded())
        return String(localized: "home.glass.meal.totals", defaultValue: "Today · \(kcal) kcal · \(protein) g protein")
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(FAColor.forest)
                    .frame(width: 44, height: 44)
                    .background(Color(hex: 0xCFEBDD), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(localized: "home.glass.meal.title", defaultValue: "Log a meal"))
                        .font(FATypography.sans(17, .semibold, relativeTo: .headline))
                        .foregroundStyle(FAColor.ink)
                    Text(subline)
                        .font(FATypography.sans(13, relativeTo: .footnote))
                        .foregroundStyle(glassSecondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .faDeepGlass(cornerRadius: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "home.glass.meal.hint", defaultValue: "Opens the camera to log a meal"))
    }
}

// MARK: - Hero: next training session

/// The training session for today: a workout the practice scheduled on the member's calendar for today wins (the earliest one
/// whose time has not passed, else the first); otherwise the habit due today that carries a `training_session_id`. Read
/// through the Training service the session screens share; nothing shows until it has loaded.
struct HomeNextSessionCard: View {
    @Environment(AppDependencies.self) private var dependencies

    /// The habit that prescribes today's session: active, due today, not yet done.
    private var habitSessionId: String? {
        guard let plan = dependencies.habits.plan else { return nil }
        let done = HabitEngine.doneIds(plan.completions, on: plan.day)
        return plan.activeHabits.first {
            $0.linkedTrainingSessionId != nil && !done.contains($0.id)
                && HabitEngine.isDue($0.frequencyRule, on: plan.day, start: $0.createdDay)
        }?.linkedTrainingSessionId
    }

    /// What the card shows: the scheduled workout (with its entry) when its session is readable, else the habit's session.
    private var resolved: (session: TrainingSession, entry: ScheduledWorkout?)? {
        let training = dependencies.training
        if let entry = dependencies.schedule.nextToday() {
            switch training.phase(for: entry.sessionId) {
            case .loaded(let session): return (session, entry)
            case .idle, .loading: return nil   // wait for it rather than flash the habit's session
            case .unavailable, .failed: break  // not readable: fall back to the habit's session
            }
        }
        if let id = habitSessionId, let session = training.session(id) { return (session, nil) }
        return nil
    }

    var body: some View {
        Group {
            if let resolved {
                HomeNextSessionContent(session: resolved.session, entry: resolved.entry)
            }
        }
        .task(id: (dependencies.schedule.nextToday()?.sessionId ?? "") + "|" + (habitSessionId ?? "")) {
            if let id = dependencies.schedule.nextToday()?.sessionId, !id.isEmpty { await dependencies.training.load(sessionId: id) }
            if let id = habitSessionId { await dependencies.training.load(sessionId: id) }
        }
    }
}

private struct HomeNextSessionContent: View {
    let session: TrainingSession
    /// The calendar entry the session comes from, when scheduled: its time shows and finishing it ticks the entry.
    let entry: ScheduledWorkout?

    private static let posterior: Set<String> = ["hamstrings", "glutes", "calves", "lats", "upper_back", "lower_back", "traps", "rear_delts", "triceps"]

    private var primary: [String] {
        var seen = Set<String>()
        return session.blocks.flatMap(\.exercise.primaryMuscles).filter { seen.insert($0).inserted }
    }

    private var secondary: [String] {
        let main = Set(primary)
        var seen = Set<String>()
        return session.blocks.flatMap(\.exercise.secondaryMuscles).filter { !main.contains($0) && seen.insert($0).inserted }
    }

    private var side: BodySide {
        let back = primary.filter { Self.posterior.contains($0) }.count
        return back * 2 > primary.count ? .back : .front
    }

    private var destination: Route {
        if let entry { return .trainingEntry(sessionId: session.id.lowercased(), entryId: entry.id.lowercased()) }
        return .training(session.id)
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(FATypography.sans(12, .semibold, relativeTo: .caption))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.white.opacity(0.16), in: Capsule())
    }

    var body: some View {
        NavigationLink(value: destination) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(String(localized: "home.glass.hero.eyebrow", defaultValue: "Next session").uppercased())
                        .font(FATypography.sans(11, .bold, relativeTo: .caption2)).tracking(0.9)
                        .foregroundStyle(Color.white.opacity(0.7))
                    Text(session.title)
                        .font(FATypography.display(24, relativeTo: .title2))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let entry { chip(ScheduleLogic.timeText(entry) ?? String(localized: "home.glass.hero.today", defaultValue: "Today")) }
                        if let minutes = session.estMinutes {
                            chip(String(localized: "home.glass.hero.minutes", defaultValue: "\(minutes) min"))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                BodyRenderView(side: side, primary: primary, secondary: secondary)
                    .frame(width: 120, height: 150)
            }
            .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .faHeroGlass(cornerRadius: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "home.glass.hero.hint", defaultValue: "Opens today's training session"))
    }
}
