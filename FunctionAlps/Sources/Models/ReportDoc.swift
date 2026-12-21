import Foundation

// "Your consultation report", structured. Source of truth: the CM OS function `member_report_doc(p_report_id)`
// (migration 382, SECURITY DEFINER, JWT only): the report's frozen document (CLINICAL `ReportDoc` v2, frozen at
// approval in `approved_snapshot.room.doc`) of a SENT + APPROVED report of the signed-in member, else `null`.
// Every word the screen shows in a block (titles, lines, cells) comes from the server; Swift only lays it out
// (rules 6 and 9). Foundation only.
//
// DECODING IS TOLERANT: a block, line, row or column that does not read is skipped, an unknown block key or
// content type is dropped, a missing field is nil. A document is never refused for one bad piece.
// It is decoded with a PLAIN decoder, not `JSON.decoder`: table `cells` are keyed by the document's own keys
// (`reason_kind`) and the snapshot's keys are snake_case, and `convertFromSnakeCase` would rename them.

/// The eleven client blocks, in document order. The server already filters to these; the app does as well.
enum ReportBlockKey: String, Sendable, CaseIterable {
    case summary, sinceLast = "since_last", discussed, agreed, actions, supplements
    case mealPlan = "meal_plan", exercisePlan = "exercise_plan", resources
    case nextSteps = "next_steps", warningSigns = "warning_signs"
}

/// `member_report_doc` answer: the wrapper plus the frozen document (nil for a report approved before ReportDoc v2).
struct ReportDocPayload: Sendable, Equatable {
    let reportId: String
    let consultationId: String?
    let language: String?
    let kind: String?
    let doc: ReportDoc?
    /// Resource slug → its https link (`/open/library/<slug>?t=<token>`), from `report_links`.
    let links: [String: String]

    /// nil when the function answered `null` (not the member's, not sent, not approved: all look the same).
    static func decode(_ data: Data) throws -> ReportDocPayload? {
        if String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "null" { return nil }
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        return ReportDocPayload(reportId: wire.reportId, consultationId: wire.consultationId, language: wire.language,
                                kind: wire.kind, doc: wire.doc, links: wire.links?.compactMapValues { $0 } ?? [:])
    }

    private struct Wire: Decodable {
        let reportId: String
        let consultationId: String?
        let language: String?
        let kind: String?
        let doc: ReportDoc?
        let links: [String: String?]?
        enum CodingKeys: String, CodingKey { case reportId = "report_id", consultationId = "consultation_id", language, kind, doc, links }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            reportId = try c.decode(String.self, forKey: .reportId)
            consultationId = try? c.decodeIfPresent(String.self, forKey: .consultationId)
            language = try? c.decodeIfPresent(String.self, forKey: .language)
            kind = try? c.decodeIfPresent(String.self, forKey: .kind)
            doc = try? c.decodeIfPresent(ReportDoc.self, forKey: .doc)
            links = try? c.decodeIfPresent([String: String?].self, forKey: .links)
        }
    }
}

struct ReportDoc: Sendable, Equatable, Decodable {
    let version: Int?
    let kind: String?
    let language: String?
    let blocks: [ReportBlock]

    private enum CodingKeys: String, CodingKey { case v, kind, language, blocks }

    init(version: Int? = 2, kind: String? = nil, language: String? = nil, blocks: [ReportBlock]) {
        self.version = version; self.kind = kind; self.language = language; self.blocks = blocks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try? c.decodeIfPresent(Int.self, forKey: .v)
        kind = try? c.decodeIfPresent(String.self, forKey: .kind)
        language = try? c.decodeIfPresent(String.self, forKey: .language)
        let lossy = (try? c.decodeIfPresent([ReportLossy<ReportBlock>].self, forKey: .blocks)) ?? []
        blocks = lossy.compactMap(\.value)
    }

    /// Blocks with something to show, in document order.
    var visibleBlocks: [ReportBlock] { blocks.filter { !$0.isEmpty } }
}

struct ReportBlock: Sendable, Equatable, Identifiable, Decodable {
    let id: String
    let key: ReportBlockKey
    let title: String
    let content: ReportBlockContent

    private enum CodingKeys: String, CodingKey { case id, key, title, content }

    init(id: String, key: ReportBlockKey, title: String, content: ReportBlockContent) {
        self.id = id; self.key = key; self.title = title; self.content = content
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let raw = try? c.decode(String.self, forKey: .key), let key = ReportBlockKey(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(forKey: .key, in: c, debugDescription: "unknown block key")
        }
        self.key = key
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? raw
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        content = (try? c.decode(ReportBlockContent.self, forKey: .content)) ?? .unknown
    }

    var isEmpty: Bool { content.isEmpty }
}

enum ReportBlockContent: Sendable, Equatable, Decodable {
    case prose([ReportParagraph])
    case lines([ReportLine], next: ReportNext?)
    case table(columns: [ReportColumn], rows: [ReportRow])
    case mealPlan(ReportMealPlan)
    case exercisePlan([ReportSession])
    case unknown

    private enum CodingKeys: String, CodingKey { case type, paragraphs, items, next, columns, rows, plan, snapshot, recipes, reasons, sessions }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = (try? c.decode(String.self, forKey: .type)) ?? ""
        switch type {
        case "prose":
            let p = (try? c.decodeIfPresent([ReportLossy<ReportParagraph>].self, forKey: .paragraphs)) ?? []
            self = .prose(p.compactMap(\.value))
        case "lines":
            let items = (try? c.decodeIfPresent([ReportLossy<ReportLine>].self, forKey: .items)) ?? []
            let next = try? c.decodeIfPresent(ReportNext.self, forKey: .next)
            self = .lines(items.compactMap(\.value), next: next)
        case "table":
            let cols = (try? c.decodeIfPresent([ReportLossy<ReportColumn>].self, forKey: .columns)) ?? []
            let rows = (try? c.decodeIfPresent([ReportLossy<ReportRow>].self, forKey: .rows)) ?? []
            self = .table(columns: cols.compactMap(\.value), rows: rows.compactMap(\.value))
        case "plan":
            switch (try? c.decode(String.self, forKey: .plan)) ?? "" {
            case "meal":
                let snap = try? c.decodeIfPresent(ReportMealSnapshot.self, forKey: .snapshot)
                let recipes = (try? c.decodeIfPresent([ReportLossy<ReportRow>].self, forKey: .recipes)) ?? []
                let reasons = (try? c.decodeIfPresent([ReportLossy<ReportReason>].self, forKey: .reasons)) ?? []
                self = .mealPlan(ReportMealPlan(snapshot: snap, recipes: recipes.compactMap(\.value), reasons: reasons.compactMap(\.value)))
            case "exercise":
                let s = (try? c.decodeIfPresent([ReportLossy<ReportSession>].self, forKey: .sessions)) ?? []
                self = .exercisePlan(s.compactMap(\.value))
            default: self = .unknown
            }
        default: self = .unknown
        }
    }

    var isEmpty: Bool {
        switch self {
        case .prose(let p): return p.allSatisfy { $0.text.isEmpty }
        case .lines(let l, let next): return l.isEmpty && next == nil
        case .table(_, let rows): return rows.isEmpty
        case .mealPlan(let m): return (m.snapshot?.cells.isEmpty ?? true) && m.recipes.isEmpty && m.reasons.isEmpty
        case .exercisePlan(let s): return s.isEmpty
        case .unknown: return true
        }
    }
}

struct ReportParagraph: Sendable, Equatable, Decodable {
    let text: String
    private enum CodingKeys: String, CodingKey { case text }
    init(text: String) { self.text = text }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct ReportLine: Sendable, Equatable, Decodable {
    let text: String
    /// "Since last time" tag: improved · new · same · worse · open (anything else is dropped).
    let tag: String?
    /// Follow-ups: `client` · `clinician`.
    let by: String?
    let resourceSlug: String?
    private enum CodingKeys: String, CodingKey { case text, tag, by, resource }
    private struct Resource: Decodable { let slug: String? }
    init(text: String, tag: String? = nil, by: String? = nil, resourceSlug: String? = nil) {
        self.text = text; self.tag = tag; self.by = by; self.resourceSlug = resourceSlug
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text).trimmingCharacters(in: .whitespacesAndNewlines)
        tag = try? c.decodeIfPresent(String.self, forKey: .tag)
        by = try? c.decodeIfPresent(String.self, forKey: .by)
        resourceSlug = (try? c.decodeIfPresent(Resource.self, forKey: .resource))?.slug
    }
}

/// Next steps: the appointment already set, or "you book it".
enum ReportNext: Sendable, Equatable, Decodable {
    case dateSet(ReportAppointment?)
    case clientBooks(bookingURL: String?)

    private enum CodingKeys: String, CodingKey { case outcome, appointment, bookingUrl }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .outcome) {
        case "date_set": self = .dateSet(try? c.decodeIfPresent(ReportAppointment.self, forKey: .appointment))
        case "client_books": self = .clientBooks(bookingURL: try? c.decodeIfPresent(String.self, forKey: .bookingUrl))
        default: throw DecodingError.dataCorruptedError(forKey: .outcome, in: c, debugDescription: "unknown outcome")
        }
    }
}

struct ReportAppointment: Sendable, Equatable, Decodable {
    let startsAt: String
    let minutes: Int?
    let typeLabel: String?
    let practitionerName: String?
    let place: String?
    let joinUrl: String?
    private enum CodingKeys: String, CodingKey { case startsAt, minutes, typeLabel, practitionerName, place = "where", joinUrl }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        startsAt = try c.decode(String.self, forKey: .startsAt)
        minutes = (try? c.decodeIfPresent(Double.self, forKey: .minutes)).map { Int($0) }
        typeLabel = try? c.decodeIfPresent(String.self, forKey: .typeLabel)
        practitionerName = try? c.decodeIfPresent(String.self, forKey: .practitionerName)
        place = try? c.decodeIfPresent(String.self, forKey: .place)
        joinUrl = try? c.decodeIfPresent(String.self, forKey: .joinUrl)
    }
}

struct ReportColumn: Sendable, Equatable, Decodable {
    let key: String
    let label: String
}

struct ReportRow: Sendable, Equatable, Decodable {
    let cells: [String: String]
    let tag: String?
    private enum CodingKeys: String, CodingKey { case cells, tag }
    init(cells: [String: String], tag: String? = nil) { self.cells = cells; self.tag = tag }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? c.decode([String: LossyString].self, forKey: .cells)) ?? [:]
        cells = raw.compactMapValues(\.value)
        tag = try? c.decodeIfPresent(String.self, forKey: .tag)
    }
}

struct ReportReason: Sendable, Equatable, Decodable {
    /// `base` · `paused`
    let kind: String?
    let text: String
}

struct ReportMealPlan: Sendable, Equatable {
    let snapshot: ReportMealSnapshot?
    let recipes: [ReportRow]
    let reasons: [ReportReason]
}

/// The frozen week grid (`room.menu_plan`): snake_case keys, as stored.
struct ReportMealSnapshot: Sendable, Equatable, Decodable {
    struct Moment: Sendable, Equatable, Decodable { let uid: String; let type: String }
    struct Cell: Sendable, Equatable, Decodable {
        let dayIndex: Int
        let momentUid: String
        let titles: [String]
        let portions: Double?
        let note: String?
        private enum CodingKeys: String, CodingKey { case dayIndex = "day_index", momentUid = "moment_uid", titles, portions, note }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            dayIndex = try c.decode(Int.self, forKey: .dayIndex)
            momentUid = try c.decode(String.self, forKey: .momentUid)
            titles = (try? c.decode([String].self, forKey: .titles)) ?? []
            portions = try? c.decodeIfPresent(Double.self, forKey: .portions)
            note = try? c.decodeIfPresent(String.self, forKey: .note)
        }
    }
    let name: String?
    let days: Int
    let weeks: Int?
    let moments: [Moment]
    let cells: [Cell]
    let diets: [String]
    let paused: [String]
    private enum CodingKeys: String, CodingKey { case name, days, weeks, moments, cells, diets, paused }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        days = (try? c.decode(Int.self, forKey: .days)) ?? 7
        weeks = try? c.decodeIfPresent(Int.self, forKey: .weeks)
        moments = ((try? c.decodeIfPresent([ReportLossy<Moment>].self, forKey: .moments)) ?? []).compactMap(\.value)
        cells = ((try? c.decodeIfPresent([ReportLossy<Cell>].self, forKey: .cells)) ?? []).compactMap(\.value)
        diets = (try? c.decodeIfPresent([String].self, forKey: .diets)) ?? []
        paused = (try? c.decodeIfPresent([String].self, forKey: .paused)) ?? []
    }
}

struct ReportSession: Sendable, Equatable, Identifiable, Decodable {
    struct Block: Sendable, Equatable, Decodable {
        let name: String
        let mode: String?
        let sets: Int?
        let reps: Int?
        let workSec: Int?
        let restSec: Int?
        let note: String?
        private enum CodingKeys: String, CodingKey { case name, mode, sets, reps, workSec, restSec, note }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            mode = try? c.decodeIfPresent(String.self, forKey: .mode)
            sets = Self.int(c, .sets); reps = Self.int(c, .reps); workSec = Self.int(c, .workSec); restSec = Self.int(c, .restSec)
            note = try? c.decodeIfPresent(String.self, forKey: .note)
        }
        private static func int(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Int? {
            (try? c.decodeIfPresent(Double.self, forKey: key)).map { Int($0) }
        }
    }
    let id: String
    let title: String
    let goal: String?
    let estMinutes: Int?
    let blocks: [Block]
    private enum CodingKeys: String, CodingKey { case id, title, goal, estMinutes, blocks }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        goal = try? c.decodeIfPresent(String.self, forKey: .goal)
        estMinutes = (try? c.decodeIfPresent(Double.self, forKey: .estMinutes)).map { Int($0) }
        blocks = ((try? c.decodeIfPresent([ReportLossy<Block>].self, forKey: .blocks)) ?? []).compactMap(\.value)
    }
}

/// Decodes one element or yields nil, so a bad element never fails its array.
struct ReportLossy<T: Decodable & Sendable>: Decodable, Sendable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

/// A string, or a number / bool written as one; anything else is nil (a table cell is never a failure).
struct LossyString: Decodable, Sendable {
    let value: String?
    init(from decoder: Decoder) throws {
        guard let c = try? decoder.singleValueContainer() else { value = nil; return }
        if let s = try? c.decode(String.self) { value = s }
        else if let d = try? c.decode(Double.self) { value = d == d.rounded() ? String(Int(d)) : String(d) }
        else if let b = try? c.decode(Bool.self) { value = b ? "true" : "false" }
        else { value = nil }
    }
}

/// Pure helpers for laying a report out. No clinical wording is made here: only structure, dates and safe links.
enum ReportDocLogic {
    static let membersHost = "members.functionalps.ch"

    /// A link the screen may open: https only.
    static func httpsURL(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let url = URL(string: raw), url.scheme?.lowercased() == "https", url.host?.isEmpty == false else { return nil }
        return url
    }

    private static func validSlug(_ slug: String) -> Bool {
        !slug.isEmpty && slug.count <= 128 && slug.first != "-"
            && slug.allSatisfy { ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") || $0 == "-" }
    }

    /// The https link of a resource: the server's (with its token) when it is a members-site link, else the plain
    /// `/open/library/<slug>`. nil for a malformed slug: never a link built from unchecked text.
    static func resourceURL(slug: String, links: [String: String]) -> URL? {
        guard validSlug(slug) else { return nil }
        if let url = httpsURL(links[slug]), url.host?.lowercased() == membersHost { return url }
        return URL(string: "https://\(membersHost)/open/library/\(slug)")
    }

    static func appointmentDate(_ iso: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return withFraction.date(from: iso) ?? plain.date(from: iso)
    }

    /// A table row as (label, value) pairs, in column order, empty cells left out. A cell whose key is not a declared column is
    /// appended after them with NO label (a data key is not wording), the usual title keys first.
    static func pairs(row: ReportRow, columns: [ReportColumn]) -> [(label: String, value: String)] {
        func text(_ key: String) -> String? {
            let v = row.cells[key]?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (v?.isEmpty ?? true) ? nil : v
        }
        var out: [(label: String, value: String)] = []
        var seen = Set<String>()
        for col in columns {
            seen.insert(col.key)
            if let v = text(col.key) { out.append((col.label, v)) }
        }
        let leading = ["item", "title", "name", "action"]
        let extra = row.cells.keys.filter { !seen.contains($0) }
            .sorted { a, b in
                let ia = leading.firstIndex(of: a) ?? leading.count, ib = leading.firstIndex(of: b) ?? leading.count
                return ia != ib ? ia < ib : a < b
            }
        for key in extra { if let v = text(key) { out.append(("", v)) } }
        return out
    }

    struct GridDay: Equatable { let index: Int; let meals: [GridMeal] }
    struct GridMeal: Equatable { let moment: String; let titles: [String]; let note: String? }

    /// The week grid by day then moment order (the snapshot's own order). A day with no meal is left out.
    static func grid(_ snap: ReportMealSnapshot) -> [GridDay] {
        let order = snap.moments.map(\.uid)
        let typeByUid = Dictionary(snap.moments.map { ($0.uid, $0.type) }, uniquingKeysWith: { a, _ in a })
        let byDay = Dictionary(grouping: snap.cells.filter { !$0.titles.isEmpty }, by: \.dayIndex)
        return byDay.keys.sorted().map { day in
            let cells = (byDay[day] ?? []).sorted { (order.firstIndex(of: $0.momentUid) ?? .max) < (order.firstIndex(of: $1.momentUid) ?? .max) }
            return GridDay(index: day, meals: cells.map {
                GridMeal(moment: moment(typeByUid[$0.momentUid] ?? ""), titles: $0.titles, note: $0.note?.isEmpty == false ? $0.note : nil)
            })
        }
    }

    /// `mid_morning_snack` → "Mid morning snack": a data key made readable, not wording.
    static func moment(_ type: String) -> String {
        let words = type.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? words : words.prefix(1).uppercased() + words.dropFirst()
    }
}
