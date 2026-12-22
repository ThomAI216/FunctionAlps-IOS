import Foundation
import Observation

/// Today's one change. Its date is the server's today, so a phone in another time zone changes the right day.
@MainActor
@Observable
final class LifeDifferentModel {
    enum Phase: Equatable { case loading, ready, failed(String) }

    private(set) var phase: Phase = .loading
    private(set) var day: FoodDay?
    private(set) var kind: DayChange.Kind?
    private(set) var busy = false
    private(set) var error: String?
    private(set) var saves = 0
    /// "HH:mm" as minutes: until when, or at what time.
    var minute = 1140
    var people = 4

    /// What was last stored from this page; it counts over the day read before it.
    private var sent: DayChange?
    private var stored = false
    @ObservationIgnored private var service: FoodLifeService?
    @ObservationIgnored private var auth: AuthService?

    var active: DayChange? { stored ? sent : day?.change }
    var life: FoodLife { service?.life ?? .standard }

    func load(_ dependencies: AppDependencies) async {
        guard phase != .ready else { return }
        phase = .loading
        service = dependencies.foodLife
        auth = dependencies.auth
        do {
            let life = try await dependencies.foodLife.loadLife().life
            guard let today = try await dependencies.foodLife.loadDays(count: 1).first else { throw AppError.unknown(detail: "no day") }
            day = today
            if let home = life.household { people = min(30, max(2, home.adults + home.children + 2)) }
            phase = .ready
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(await words(for: error))
        }
    }

    func choose(_ next: DayChange.Kind) {
        kind = kind == next ? nil : next
        error = nil
        switch next {
        case .lateMeeting: minute = 1170
        case .eatingOut: minute = dinner
        default: break
        }
    }

    private var dinner: Int {
        let meal = day?.meals.last { $0.slot == .dinner }
        return DialClock.minutes(meal?.at) ?? 1170
    }

    @discardableResult
    func send(custom: LifeDay? = nil) async -> Bool {
        guard let kind else { return false }
        var change = DayChange(kind: kind, at: nil, people: nil, day: nil)
        switch kind {
        case .lateMeeting, .eatingOut: change.at = DialClock.text(minute)
        case .guests: change.people = people
        case .custom:
            guard let custom else { return false }
            change.day = custom
        case .sleptBadly, .noTime, .travelling: break
        }
        return await write(change)
    }

    func usual() async {
        if await write(nil) { kind = nil }
    }

    private func write(_ change: DayChange?) async -> Bool {
        guard let service, let date = day?.date, !busy else { return false }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await service.setChange(change, day: date)
        } catch {
            self.error = await words(for: error)
            return false
        }
        sent = change
        stored = true
        saves += 1
        // Stored either way: a day that cannot be read again only misses its new times.
        do {
            if let fresh = try await service.loadDays(from: date, count: 1).first { day = fresh }
        } catch {
            self.error = String(localized: "life.different.stale", defaultValue: "It is saved, but I couldn't work out the new times just now.")
        }
        return true
    }

    private func words(for error: any Error) async -> String {
        guard let app = error as? AppError else { return AppError.unknown(detail: "").userMessage }
        if case .unauthorized = app { await auth?.handleUnauthorized() }
        return app.userMessage
    }
}
