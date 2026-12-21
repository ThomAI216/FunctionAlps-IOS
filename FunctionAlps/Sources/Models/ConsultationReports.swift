import Foundation

// "Your consultation reports" (Documents). Source of truth: the CM OS function `member_consultation_reports()`
// (SECURITY DEFINER, JWT only; migration 20261113000100): the member's SENT and APPROVED consultation reports with
// the facts of their consultation. It returns facts only (date, kind, who, mode, length), never the report's text:
// the report itself opens through its document release (`member_documents()` row of kind `report` whose
// `link_path` is `/dashboard/reports/<report_id>`), exactly as the members web does. Foundation only.

/// One row of `member_consultation_reports()`. Columns in camelCase (`JSON.decoder` converts). Every column but the
/// report id is optional: a missing practitioner or duration never fails the list.
struct ConsultationReport: Decodable, Sendable, Equatable, Identifiable {
    let reportId: String
    /// `client_final` · `kickoff` (anything else reads as a plain consultation report).
    let reportKind: String?
    let consultationId: String?
    let consultationAt: Date?
    let callKind: String?
    let practitionerFirstName: String?
    let practitionerLastName: String?
    let practitionerName: String?
    let isVideo: Bool?
    let durationMinutes: Int?

    var id: String { reportId }

    init(reportId: String, reportKind: String? = nil, consultationId: String? = nil, consultationAt: Date? = nil,
         callKind: String? = nil, practitionerFirstName: String? = nil, practitionerLastName: String? = nil,
         practitionerName: String? = nil, isVideo: Bool? = nil, durationMinutes: Int? = nil) {
        self.reportId = reportId; self.reportKind = reportKind; self.consultationId = consultationId
        self.consultationAt = consultationAt; self.callKind = callKind
        self.practitionerFirstName = practitionerFirstName; self.practitionerLastName = practitionerLastName
        self.practitionerName = practitionerName; self.isVideo = isVideo; self.durationMinutes = durationMinutes
    }

    private enum CodingKeys: String, CodingKey {
        case reportId, reportKind, consultationId, consultationAt, callKind
        case practitionerFirstName, practitionerLastName, practitionerName, isVideo, durationMinutes
    }

    /// A date or a number that does not read becomes nil, never a failed list.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reportId = try c.decode(String.self, forKey: .reportId)
        reportKind = try? c.decodeIfPresent(String.self, forKey: .reportKind)
        consultationId = try? c.decodeIfPresent(String.self, forKey: .consultationId)
        consultationAt = try? c.decodeIfPresent(Date.self, forKey: .consultationAt)
        callKind = try? c.decodeIfPresent(String.self, forKey: .callKind)
        practitionerFirstName = try? c.decodeIfPresent(String.self, forKey: .practitionerFirstName)
        practitionerLastName = try? c.decodeIfPresent(String.self, forKey: .practitionerLastName)
        practitionerName = try? c.decodeIfPresent(String.self, forKey: .practitionerName)
        isVideo = try? c.decodeIfPresent(Bool.self, forKey: .isVideo)
        durationMinutes = try? c.decodeIfPresent(Int.self, forKey: .durationMinutes)
    }
}

/// A consultation report joined with the document release that opens it (nil: no live release row came back).
struct ConsultationReportEntry: Sendable, Equatable, Identifiable {
    let report: ConsultationReport
    let document: MemberDocument?
    var id: String { report.reportId }
    /// "New" until the member opened the release. A report with no release row is not marked.
    var isNew: Bool { document?.isNew ?? false }
}

enum ConsultationReportsLogic {
    /// The path of a report on the members site (also a release's `link_path`).
    static func linkPath(reportId: String) -> String { "/dashboard/reports/\(reportId.lowercased())" }

    /// The report id a release's `link_path` points at, nil for any other path.
    static func reportId(fromLinkPath path: String?) -> String? {
        guard let path = path?.trimmingCharacters(in: .whitespacesAndNewlines),
              path.lowercased().hasPrefix("/dashboard/reports/") else { return nil }
        let tail = path.dropFirst("/dashboard/reports/".count)
        let id = tail.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        return UUID(uuidString: String(id)) == nil ? nil : String(id).lowercased()
    }

    /// Newest consultation first (undated last, stable), each joined with its release.
    static func entries(reports: [ConsultationReport], documents: [MemberDocument]) -> [ConsultationReportEntry] {
        var byReport: [String: MemberDocument] = [:]
        for doc in documents where doc.kind == .report {
            if let id = reportId(fromLinkPath: doc.linkPath), byReport[id] == nil { byReport[id] = doc }
        }
        let ordered = reports.enumerated().sorted { a, b in
            switch (a.element.consultationAt, b.element.consultationAt) {
            case let (x?, y?): x != y ? x > y : a.offset < b.offset
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): a.offset < b.offset
            }
        }.map(\.element)
        return ordered.map { ConsultationReportEntry(report: $0, document: byReport[$0.reportId.lowercased()]) }
    }

    /// The release ids the section already shows, so the plain list does not show the same report twice.
    static func claimedDocumentIds(_ entries: [ConsultationReportEntry]) -> Set<String> {
        Set(entries.compactMap { $0.document?.id })
    }

    static func title(_ report: ConsultationReport) -> String {
        report.reportKind == "kickoff"
            ? String(localized: "documents.consult.title.kickoff", defaultValue: "Your kick-off consultation")
            : String(localized: "documents.consult.title.report", defaultValue: "Your consultation report")
    }

    /// "10 Dec 2026 · with Alessandra · Video · 45 min": only the parts the row has. The practitioner's first name
    /// when the function sent one, else the first word of the full name.
    static func subtitle(_ report: ConsultationReport) -> String {
        var parts: [String] = []
        if let date = report.consultationAt { parts.append(date.formatted(.dateTime.day().month(.abbreviated).year())) }
        let first = clean(report.practitionerFirstName) ?? clean(report.practitionerName)?.split(separator: " ").first.map(String.init)
        if let first {
            parts.append(String(format: String(localized: "documents.consult.with", defaultValue: "with %@"), first))
        }
        if let isVideo = report.isVideo, isVideo { parts.append(String(localized: "documents.consult.video", defaultValue: "Video")) }
        if let minutes = report.durationMinutes, minutes > 0 {
            parts.append(String(format: String(localized: "documents.consult.minutes", defaultValue: "%d min"), minutes))
        }
        return parts.joined(separator: " · ")
    }

    private static func clean(_ s: String?) -> String? {
        let t = s?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t?.isEmpty ?? true) ? nil : t
    }

    /// `functionalps://documents/report/<id>`: the deep link a "your report is ready" push carries. nil unless the
    /// id is a UUID (anything else lands on the plain Documents page: `NotificationRouting` falls back to it).
    static func route(reportId: String) -> URL? {
        let id = reportId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard UUID(uuidString: id) != nil else { return nil }
        return URL(string: "functionalps://documents/report/\(id.lowercased())")
    }
}
