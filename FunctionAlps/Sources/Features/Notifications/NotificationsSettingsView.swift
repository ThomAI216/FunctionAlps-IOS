import SwiftUI
import UserNotifications

/// Settings → Notifications. The member owns every reminder: which, when, and the quiet window.
/// Changes save to `patient_notification_preferences` and re-plan the phone's pending set at once.
struct NotificationsSettingsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var prefs: NotificationPrefs = .default
    @State private var loaded = false
    @State private var saveError: String?

    private var service: NotificationService { dependencies.notifications }

    var body: some View {
        FuelScene(
            title: String(localized: "notif.settings.title", defaultValue: "Notifications"),
            look: .night,
            backLabel: backLabel
        ) {
            hero
        } sheet: {
            VStack(alignment: .leading, spacing: 0) {
                permissionCard
                yourDay
                practitioner
                rhythm
                if let saveError {
                    Text(saveError).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(ProfilePalette.red)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                }
            }
        }
        .task {
            await service.refreshAuthorization()
            if let member = try? await dependencies.members.currentMember() { await service.loadPrefs(patientId: member.patientId, force: true) }
            prefs = service.prefs
            loaded = true
        }
        .onChange(of: prefs) { _, new in
            guard loaded else { return }
            Task {
                do {
                    try await service.save(new)
                    saveError = nil
                    await service.replan(snapshot: nil, wearables: dependencies.wearables)
                } catch let e as AppError { saveError = e.userMessage } catch { saveError = String(describing: error) }
            }
        }
    }

    /// Named only when Settings is the page behind (a supplement's page opens this one too).
    private var backLabel: String? {
        guard router.tab == .profile, router.profilePath.dropLast().last == .settings else { return nil }
        return String(localized: "settings.title", defaultValue: "Settings")
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "notif.footer", defaultValue: "Notifications never carry health details — just a nudge and a link. Everything stays in the app."))
                .font(FATypography.sans(15, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
            FineArt(.voice)
                .frame(height: 92)
                .padding(.horizontal, -20)
                .padding(.top, 10)
                .padding(.bottom, -20)
                .allowsHitTesting(false)
        }
    }

    // MARK: Sections

    private var yourDay: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "notif.section.day", defaultValue: "Your day"))
            timedRow(String(localized: "notif.row.evening", defaultValue: "Evening check-in"), sub: String(localized: "notif.row.evening.sub", defaultValue: "A look back on the day — energy, focus, mood, digestion"), on: $prefs.eveningEnabled, time: $prefs.eveningTime)
                .profileRowLine()
            toggleRow(String(localized: "notif.row.supplements", defaultValue: "Supplement reminders"),
                      sub: String(localized: "notif.row.supplements.sub", defaultValue: "One reminder per moment, only on days something is due"),
                      on: $prefs.supplementRemindersEnabled)
                .profileRowLine()
            if prefs.supplementRemindersEnabled {
                ForEach(SupplementMoment.timed, id: \.self) { moment in
                    supplementTimeRow(moment).padding(.leading, 16).profileRowLine()
                }
                if prefs.quietHoursEnabled {
                    Text(String(localized: "notif.supplements.quiet", defaultValue: "Quiet hours \(prefs.quietStart)–\(prefs.quietEnd) are respected."))
                        .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .profileRowLine()
                }
            }
            toggleRow(String(localized: "notif.row.mealReminders", defaultValue: "Meal not logged"), sub: String(localized: "notif.row.mealReminders.sub", defaultValue: "Lunch at 13:30 and dinner at 20:15 — only when nothing was logged"), on: $prefs.mealRemindersEnabled)
                .profileRowLine()
            toggleRow(String(localized: "notif.row.followup", defaultValue: "How do you feel?"), sub: String(localized: "notif.row.followup.sub", defaultValue: "2½ hours after a meal, once a day at most"), on: $prefs.postMealFollowupEnabled)
                .profileRowLine()
            toggleRow(String(localized: "notif.row.workouts", defaultValue: "Workout reminders"),
                      sub: String(localized: "notif.row.workouts.sub", defaultValue: "At the time your practitioner set, or 08:00 when there is none"),
                      on: Binding(get: { service.workoutRemindersEnabled }, set: { service.setWorkoutReminders($0) }))
                .profileRowLine()
            toggleRow(String(localized: "notif.row.walks", defaultValue: "Your walks"),
                      sub: String(localized: "notif.row.walks.sub", defaultValue: "After a meal, or when you walk for long"),
                      on: Binding(get: { service.walksEnabled }, set: { service.setWalks($0) }))
                .profileRowLine()
            toggleRow(String(localized: "notif.row.health", defaultValue: "Apple Health"),
                      sub: String(localized: "notif.row.health.sub", defaultValue: "When your nights and steps stop arriving"),
                      on: Binding(get: { service.healthEnabled }, set: { service.setHealth($0) }))
                .profileRowLine(last: true)
        }
    }

    private var practitioner: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "notif.section.practitioner", defaultValue: "From your practitioner"))
                .padding(.top, 30)
            toggleRow(String(localized: "notif.row.messages", defaultValue: "New message"), sub: nil, on: $prefs.messagesEnabled)
                .profileRowLine()
            toggleRow(String(localized: "notif.row.reports", defaultValue: "Report ready"), sub: String(localized: "notif.row.reports.sub", defaultValue: "When your practitioner approves a report for you"), on: $prefs.reportsEnabled)
                .profileRowLine()
            toggleRow(String(localized: "notif.row.careplan", defaultValue: "Care plan updated"), sub: nil, on: $prefs.carePlanEnabled)
                .profileRowLine(last: true)
        }
    }

    private var rhythm: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "notif.section.rhythm", defaultValue: "Rhythm"))
                .padding(.top, 30)
            toggleRow(String(localized: "notif.row.weekly", defaultValue: "Weekly summary"), sub: String(localized: "notif.row.weekly.sub", defaultValue: "Sunday, 18:00"), on: $prefs.weeklySummaryEnabled)
                .profileRowLine()
            toggleRow(String(localized: "notif.row.quiet", defaultValue: "Quiet hours"), sub: String(localized: "notif.row.quiet.sub", defaultValue: "Reminders wait until the window ends"), on: $prefs.quietHoursEnabled)
                .profileRowLine(last: true)
            if prefs.quietHoursEnabled {
                HStack(spacing: 12) {
                    timeField(String(localized: "notif.quiet.from", defaultValue: "From"), $prefs.quietStart)
                    timeField(String(localized: "notif.quiet.until", defaultValue: "Until"), $prefs.quietEnd)
                }
                .padding(.top, 8)
            }
        }
    }

    // MARK: Permission

    @ViewBuilder
    private var permissionCard: some View {
        switch service.authorization {
        case .denied:
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "notif.denied.title", defaultValue: "Notifications are off for FunctionAlps"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(ProfilePalette.red)
                permissionBody(String(localized: "notif.denied.body", defaultValue: "Turn them on in iOS Settings to receive your reminders and your practitioner's messages."))
                FuelButton(title: String(localized: "notif.denied.open", defaultValue: "Open iOS Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            .fuelPane()
            .padding(.bottom, 26)
        case .notDetermined:
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "notif.ask.title", defaultValue: "Allow reminders"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                permissionBody(String(localized: "notif.ask.body", defaultValue: "Your check-ins, meals not logged, how a meal felt, and news from your practitioner."))
                FuelButton(title: String(localized: "notif.ask.cta", defaultValue: "Turn on notifications")) {
                    Task { await service.askIfNeeded(direct: true); await service.replan(snapshot: nil, wearables: dependencies.wearables) }
                }
            }
            .fuelPane()
            .padding(.bottom, 26)
        default:
            EmptyView()
        }
    }

    private func permissionBody(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Rows

    private func toggleRow(_ label: String, sub: String?, on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let sub { Text(sub).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .tint(HomeTheme.day.green)
    }

    private func timedRow(_ label: String, sub: String? = nil, on: Binding<Bool>, time: Binding<String>) -> some View {
        VStack(spacing: 8) {
            toggleRow(label, sub: sub, on: on)
            if on.wrappedValue {
                HStack {
                    Text(String(localized: "notif.at", defaultValue: "At")).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                    Spacer()
                    DatePicker("", selection: timeBinding(time), displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.compact).tint(HomeTheme.day.green)
                }
            }
        }
    }

    /// One supplement moment: its name, "Only if something is due", and its time.
    private func supplementTimeRow(_ moment: SupplementMoment) -> some View {
        let times = $prefs.supplementTimes
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(moment.displayName).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Text(String(localized: "notif.supplements.onlyIfDue", defaultValue: "Only if something is due"))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            Spacer()
            DatePicker("", selection: timeBinding(Binding(get: { times.wrappedValue.time(for: moment) }, set: { times.wrappedValue.set($0, for: moment) })),
                       displayedComponents: .hourAndMinute)
                .labelsHidden().datePickerStyle(.compact).tint(HomeTheme.day.green)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "notif.supplements.a11y", defaultValue: "\(moment.displayName) reminder time"))
    }

    /// One end of the quiet window, on its night colour.
    private func timeField(_ label: String, _ time: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(FATypography.sans(15, relativeTo: .subheadline))
            DatePicker(label, selection: timeBinding(time), displayedComponents: .hourAndMinute)
                .labelsHidden().datePickerStyle(.compact).tint(Color.white)
                .environment(\.colorScheme, .dark)
                .frame(minHeight: 44)
        }
        .fuelGroundCard(.night, padding: 16, radius: 26)
    }

    /// `HH:mm` ⇄ a Date on today's calendar (only the clock part matters).
    private func timeBinding(_ text: Binding<String>) -> Binding<Date> {
        Binding<Date>(
            get: {
                let p = NotificationPrefs.parse(text.wrappedValue) ?? (hour: 8, minute: 0)
                return Calendar.current.date(bySettingHour: p.hour, minute: p.minute, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                text.wrappedValue = String(format: "%02d:%02d", c.hour ?? 8, c.minute ?? 0)
            }
        )
    }
}
