import Foundation
import Testing
@testable import FunctionAlps

@Suite("The one check-in: its cards, its questions and where each answer is kept")
struct CheckinSheetTests {
    @Test("Each moment has its own cards, sleep first")
    func cards() {
        #expect(CheckinSheet.cards(.morning) == [.sleep, .motivation, .mood, .energy])
        #expect(CheckinSheet.hidden(.morning) == [.focus, .stress, .digestion])
        #expect(CheckinSheet.cards(.daily) == [.sleep, .energy, .focus, .mood, .stress, .digestion])
    }

    @Test("A card's answer reads back as it was set, in both moments")
    func roundTrip() {
        for kind in [CheckinSheet.Kind.morning, .daily] {
            for card in CheckinSheet.cards(kind) + CheckinSheet.hidden(kind) {
                var sheet = CheckinSheet(kind: kind)
                #expect(sheet.step(card) == nil)
                sheet.setStep(card, 5)
                #expect(sheet.step(card) == 5)
            }
        }
    }

    @Test("Motivation is not one of the ring's six")
    func ringIgnoresMotivation() {
        var sheet = CheckinSheet(kind: .morning)
        sheet.setStep(.motivation, 9)
        #expect(sheet.values.values.isEmpty)
    }

    @Test("The morning's mood is the day's feeling, never the evening's answer")
    func answersStayApart() {
        let saved = CheckinSheet(kind: .morning)
        var sheet = saved
        sheet.setStep(.mood, 7)
        #expect(sheet.changesFeeling(from: saved))
        #expect(!sheet.changesMorningRow(from: saved) && !sheet.changesDailyRow(from: saved) && !sheet.changesDigestion(from: saved))
    }

    @Test("Last night goes to the morning row, whichever check-in it was told in")
    func nightRow() {
        for kind in [CheckinSheet.Kind.morning, .daily] {
            let saved = CheckinSheet(kind: kind)
            var sheet = saved
            sheet.setNight(bed: "23:00", wake: "07:00")
            #expect(sheet.changesMorningRow(from: saved) && !sheet.changesDailyRow(from: saved))
            #expect(sheet.hours == 8)
        }
    }

    @Test("Digestion alone is not the check-in")
    func digestionAlone() {
        let saved = CheckinSheet(kind: .daily)
        var sheet = saved
        sheet.setStep(.digestion, 6)
        #expect(sheet.changesDigestion(from: saved) && !sheet.countsAsCheckin(from: saved))
    }

    @Test("An unanswered card offers no follow-up; a late night asks first what kept them up")
    func questions() {
        let empty = CheckinSheet(kind: .daily)
        #expect([SignalKind.energy, .focus, .mood].allSatisfy { empty.items($0).isEmpty })
        #expect(empty.items(.digestion).map(\.id) == [CheckinItem.flags.id])   // the red flags never wait for an answer
        #expect(empty.items(.sleep).first?.id == "sleep.latency")
        var late = empty
        late.setNight(bed: "01:10", wake: "07:30")
        #expect(late.items(.sleep).first?.id == "sleep.kept_up")
    }

    @Test("Stress is its own card: kept as calm, read as tension, with its own questions, in both moments")
    func stress() {
        #expect((1...10).map(SignalKind.stress.shown) == Array((1...10).reversed()))
        #expect((1...10).map(SignalKind.mood.shown) == Array(1...10))
        for kind in [CheckinSheet.Kind.morning, .daily] {
            let saved = CheckinSheet(kind: kind)
            var sheet = saved
            #expect(sheet.items(.stress).isEmpty)
            sheet.setStep(.stress, SignalKind.stress.shown(9))   // the slider near "tense"
            #expect(sheet.answers[.stress]?.sliders["calm"] == 20)
            #expect(sheet.items(.stress).map(\.id) == ["stress.source", "stress.body_signs"])
            #expect(sheet.countsAsCheckin(from: saved))
            #expect(sheet.summary(of: ["stress.calm"]).hasSuffix(" 9"))
        }
        var mood = CheckinSheet(kind: .daily)
        mood.setStep(.mood, 3)
        #expect(!mood.items(.mood).contains { $0.id.contains("stress") })
    }

    @Test("The dip is asked once: under focus when it was low, else under energy")
    func dip() {
        var sheet = CheckinSheet(kind: .daily)
        sheet.setStep(.energy, 2)
        #expect(sheet.items(.energy).contains { $0.id == "energy.worst_dip" })
        sheet.setStep(.focus, 2)
        #expect(!sheet.items(.energy).contains { $0.id == "energy.worst_dip" })
        #expect(sheet.items(.focus).map(\.id) == ["energy.worst_dip"])
    }
}

@Suite("The member's own answers come first")
struct PickHistoryTests {
    private var keptUp: CheckinQuestion {
        var sheet = CheckinSheet(kind: .morning)
        sheet.setNight(bed: "01:10", wake: "09:15")
        for case .question(let q) in sheet.items(.sleep) where q.path == "sleep.kept_up" { return q }
        return CheckinSheet.latency
    }

    @Test("Without a past, the question keeps its order: six in front, a late night's good reasons among them")
    func fresh() {
        let out = PickHistory().arranged(keptUp)
        #expect(out.options == keptUp.options && out.front == 6)
        #expect(keptUp.options.dropFirst(2).prefix(3).map(\.key) == ["late_work", "good_company", "night_out"])
        #expect(keptUp.options.count <= 16)   // checkin-extract refuses a longer list
    }

    @Test("What was picked before leads, the most picked first, and nothing is lost")
    func past() {
        var history = PickHistory()
        history.add(moment: ["kept_up": ["late_work", "screen"], "woke_why": ["noise"]])
        history.add(moment: ["keptUp": ["late_work"]])   // the decoder may hand the group back camel-cased
        let out = history.arranged(keptUp)
        #expect(out.options.prefix(3).map(\.key) == ["late_work", "screen", "mind_racing"])
        #expect(out.front == 6 && Set(out.options.map(\.key)) == Set(keptUp.options.map(\.key)))
    }

    @Test("A scale, or a short question, is never reordered or folded")
    func short() {
        var history = PickHistory()
        history.add("sleep.latency", ["gt_60"])
        let out = history.arranged(CheckinSheet.latency)
        #expect(out.options == CheckinSheet.latency.options && out.front == out.options.count)
    }
}

@Suite("The night on its slider")
struct NightRangeTests {
    @Test("Clock to place and back; outside the slider it rests at the nearest end")
    func positions() {
        #expect(NightRange.position("20:00") == 0)
        #expect(NightRange.position("23:30") == 210)
        #expect(NightRange.position("07:00") == 660)
        #expect(NightRange.position("12:00") == 960)
        #expect(NightRange.position("13:00") == 960)
        #expect(NightRange.position("19:00") == 0)
        #expect(NightRange.clock(210) == "23:30" && NightRange.clock(660) == "07:00")
    }

    @Test("Handles snap to five minutes, stay on the slider and an hour apart")
    func moves() {
        #expect(NightRange.moved(.bed, to: 212.4, bed: 0, wake: 660).bed == 210)
        #expect(NightRange.moved(.bed, to: 900, bed: 0, wake: 660).bed == 600)
        #expect(NightRange.moved(.wake, to: 10, bed: 210, wake: 660).wake == 270)
        #expect(NightRange.moved(.wake, to: 2000, bed: 210, wake: 660).wake == 960)
    }

    @Test("The usual night needs three nights; the larger shift counts")
    func shift() {
        #expect(NightRange.shift(bed: 210, wake: 660, last: [(210, 660), (210, 660)]) == nil)
        #expect(NightRange.shift(bed: 280, wake: 670, last: [(210, 660), (210, 660), (210, 660)]) == 70)
    }

    @Test("Late means half past midnight or later")
    func late() {
        #expect(NightRange.isLate("00:30") && NightRange.isLate("02:00"))
        #expect(!NightRange.isLate("00:25") && !NightRange.isLate("23:50") && !NightRange.isLate(nil))
    }
}
