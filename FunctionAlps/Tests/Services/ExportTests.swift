import Foundation
import Testing
@testable import FunctionAlps

/// "Export my data" (owner, 2026-11-12): no pattern the practitioner has not validated.
/// `nb_user_patterns_self_select` (RLS) returns only validated, patient-visible rows to the member's own session, so the
/// export is compliant as long as it reads through that session — `AccountService.exportBundle` → `backend.dataRows`.
@Suite("Data export")
struct ExportTests {
    @Test("Patterns are read through the member-session path (RLS-filtered), and the bundle carries them")
    func patternsComeFromTheMemberSession() async throws {
        let backend = RecordingBackend()
        let data = await AccountService(backend: backend).exportBundle(patientId: "p1")
        #expect(backend.calls.contains("rows:nb_user_patterns"))
        #expect(ExportTables.ordered.contains { $0.key == "patterns" && $0.table == "nb_user_patterns" })
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["patterns"] != nil)
        #expect(json["userId"] as? String == "p1")
        #expect((json["couldNotRead"] as? [String])?.isEmpty == true)
    }

    @Test("Every table is asked for once, and food, supplements, feelings and workouts are in the copy")
    func theCopyIsComplete() async throws {
        let backend = RecordingBackend()
        _ = await AccountService(backend: backend).exportBundle(patientId: "p1")
        #expect(Set(ExportTables.ordered.map(\.key)).count == ExportTables.ordered.count)
        for table in ["member_food_life", "member_day_changes", "member_pantry_items", "member_paid_prices", "member_drinks", "member_drink_habits", "member_supplement_items", "member_supplement_ticks", "supplement_logs", "patient_day_feelings", "patient_checkin_moments", "training_session_runs", "wearable_daily"] {
            #expect(backend.calls.filter { $0 == "rows:\(table)" }.count == 1, "\(table)")
        }
    }

    @Test("A long history is read to its end, in order, rows untouched")
    func pagesJoin() async throws {
        let all = (0..<5).map { "{\"n\":\($0),\"x\":1.10}" }
        for total in 0...5 {
            var asked = 0
            let data = try await ExportPages.joined(size: 2) { offset, limit in
                asked += 1
                return Data("[\(all[..<total].dropFirst(offset).prefix(limit).joined(separator: ","))]".utf8)
            }
            #expect(String(decoding: data, as: UTF8.self) == "[\(all[..<total].joined(separator: ","))]")
            #expect(asked == total / 2 + 1)
        }
    }

    @Test("A page that is not a list is an error, not an empty part")
    func badPage() async {
        await #expect(throws: (any Error).self) { try await ExportPages.joined { _, _ in Data("{}".utf8) } }
    }
}
