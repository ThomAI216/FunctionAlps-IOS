import Foundation

/// One workout the practice put on the member's calendar (`member_scheduled_workouts`, CLINICAL migration 385): a library
/// session on a day, at an optional time. The workout itself opens as ever (`member_training_session`); this is only
/// the "when". Decoded leniently: only the id is required, so one odd row never hides the week.
struct ScheduledWorkout: Decodable, Sendable, Equatable, Identifiable {
    enum Status: String, Sendable, Equatable { case sent, done, skipped, other }

    let id: String
    let sessionId: String
    /// `YYYY-MM-DD`, the member's own calendar day.
    let scheduledOn: String
    /// `HH:mm` (seconds, if any, dropped); nil = no set time.
    let startTime: String?
    let status: Status
    let note: String?
    let title: String
    let estMinutes: Int?
    let hasVideo: Bool
    let blockCount: Int

    init(id: String, sessionId: String, scheduledOn: String, startTime: String? = nil, status: Status = .sent, note: String? = nil,
         title: String = "", estMinutes: Int? = nil, hasVideo: Bool = false, blockCount: Int = 0) {
        self.id = id
        self.sessionId = sessionId
        self.scheduledOn = scheduledOn
        self.startTime = startTime
        self.status = status
        self.note = note
        self.title = title
        self.estMinutes = estMinutes
        self.hasVideo = hasVideo
        self.blockCount = blockCount
    }

    private enum CodingKeys: String, CodingKey { case id, sessionId, scheduledOn, startTime, status, note, title, estMinutes, hasVideo, blockCount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        sessionId = (try? c.decodeIfPresent(String.self, forKey: .sessionId)) ?? ""
        scheduledOn = String(((try? c.decodeIfPresent(String.self, forKey: .scheduledOn)) ?? "").prefix(10))
        let rawTime = (try? c.decodeIfPresent(String.self, forKey: .startTime)) ?? nil
        startTime = rawTime.flatMap { NotificationPrefs.parse(String($0.prefix(5))) }.map { String(format: "%02d:%02d", $0.hour, $0.minute) }
        status = ((try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil).map { Status(rawValue: $0.lowercased()) ?? .other } ?? .sent
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? nil
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        estMinutes = (try? c.decodeIfPresent(Int.self, forKey: .estMinutes)) ?? nil
        hasVideo = (try? c.decodeIfPresent(Bool.self, forKey: .hasVideo)) ?? false
        blockCount = (try? c.decodeIfPresent(Int.self, forKey: .blockCount)) ?? 0
    }

    var isDone: Bool { status == .done }
    /// Still to do: sent and not ticked. Done and skipped entries never trigger a reminder or the "next" card.
    var isOpen: Bool { status == .sent }
}
