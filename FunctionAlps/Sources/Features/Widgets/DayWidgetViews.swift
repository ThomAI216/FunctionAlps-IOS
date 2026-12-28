import AppIntents
import SwiftUI
import WidgetKit

// "Your day" on the Home Screen (owner, 2026-12-28, from the approved pictures): the whole circle with a list beside it, or the day as an
// arc. The wide ones show the day and nothing else; the large ones have the list under it and one thin button in the middle to talk to Orbi.
// Drawn on 383 points and scaled to the phone's: `k` is 1 there.

/// Everything a "Your day" widget shows at one moment.
struct DayWidgetFace {
    let day: YourDaySnapshot
    let minute: Int
    /// The thing of the moment, and when.
    let title: String
    let sub: String?
    let greeting: String
    let talk: URL

    var now: YourDayNow { YourDayNow(day, at: minute) }
    var scenery: DayScenery { .pick(day: day.date, minute: minute) }
    var tones: TaskTones { .on(scenery) }

    /// "2 of 5 done".
    var tally: String? {
        guard !day.actions.isEmpty else { return nil }
        let done = day.actions.filter(\.done).count, all = day.actions.count
        return String(localized: "widget.day.tally", defaultValue: "\(done) of \(all) done")
    }
}

struct DayGroundView: View {
    let scenery: DayScenery

    var body: some View { WidgetGround { scenery.picture(tall: $0) ?? "orbi-ground-dusk" } }
}

/// The whole circle, and beside it what this moment is for and what comes next.
struct DayCircleMedium: View {
    let face: DayWidgetFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 383, g.size.height / 180), items = face.day.items(at: face.minute, limit: 3)
            HStack(spacing: 12 * k) {
                YourDayCircle(day: face.day, minute: face.minute).frame(width: 164 * k, height: 164 * k)
                VStack(alignment: .leading, spacing: 0) {
                    DayHead(face: face, item: headItem(items), k: k, size: 20)
                    ForEach(rest(items).prefix(2)) { DayLine(item: $0, face: face, k: k, wide: false) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .padding(.leading, 8 * k).padding(.trailing, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
            .background { DayGroundView(scenery: face.scenery) }
        }
        .foregroundStyle(.white)
    }

    private func headItem(_ items: [YourDaySnapshot.Item]) -> YourDaySnapshot.Item? { face.now.headRow.flatMap { row in items.first { $0.id == row.id } } }
    private func rest(_ items: [YourDaySnapshot.Item]) -> [YourDaySnapshot.Item] { items.filter { $0.id != face.now.headRow?.id } }
}

/// One widget for both: the circle, three things to do, and Orbi to talk to.
struct DayCircleLarge: View {
    let face: DayWidgetFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 383, g.size.height / 384), items = face.day.items(at: face.minute, limit: 3)
            VStack(spacing: 0) {
                HStack(spacing: 14 * k) {
                    YourDayCircle(day: face.day, minute: face.minute).frame(width: 178 * k, height: 178 * k)
                    VStack(alignment: .leading, spacing: 7 * k) {
                        Text(verbatim: items.isEmpty ? face.title : face.greeting).font(.custom(FATypography.displayFace, fixedSize: 27 * k)).lineLimit(3).minimumScaleFactor(0.6)
                        if let line = items.isEmpty ? face.sub : face.tally { Text(verbatim: line).font(.custom(FATypography.sansFace, fixedSize: 15 * k)).opacity(0.92).lineLimit(2) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 12 * k).padding(.trailing, 10 * k)
                Spacer(minLength: 0)
                ForEach(items) { DayLine(item: $0, face: face, k: k, wide: true) }
                Spacer(minLength: 0)
                DayTalk(url: face.talk, k: k)
            }
            .padding(.top, 10 * k).padding(.bottom, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
            .background { DayGroundView(scenery: face.scenery) }
        }
        .foregroundStyle(.white)
    }
}

/// The day from waking to bed as an arc over the thing of the moment.
struct DayArcMedium: View {
    let face: DayWidgetFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 383, g.size.height / 180), items = face.day.items(at: face.minute, limit: 3), head = face.now.headRow
            ZStack(alignment: .top) {
                YourDayArc(day: face.day, minute: face.minute, bend: 0.23).frame(width: 343 * k, height: 106 * k).padding(.top, 13 * k)
                VStack(spacing: 0) {
                    DayHead(face: face, item: items.first { $0.id == head?.id }, k: k, size: 23).fixedSize(horizontal: true, vertical: false).frame(maxWidth: 270 * k)
                        .padding(.top, 58 * k)
                    Spacer(minLength: 0)
                    HStack(spacing: 6 * k) {
                        ForEach(items.filter { $0.id != head?.id }.prefix(2)) { DayLine(item: $0, face: face, k: k, wide: false, small: true) }
                    }
                    .padding(.horizontal, 10 * k).padding(.bottom, 8 * k)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .background { DayGroundView(scenery: face.scenery) }
        }
        .foregroundStyle(.white)
    }
}

/// The large arc: the orb of the day under it, three things to do, and the button to talk.
struct DayArcLarge: View {
    let face: DayWidgetFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 383, g.size.height / 384), items = face.day.items(at: face.minute, limit: 3)
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    YourDayArc(day: face.day, minute: face.minute, bend: 0.36).frame(width: 347 * k, height: 150 * k)
                    VStack(spacing: 2 * k) {
                        KeptColours(size: CGSize(width: 92 * k, height: 92 * k)) { WidgetDayOrb(share: face.day.share, size: 92 * k) }
                        if let line = items.isEmpty ? face.title : face.tally { Text(verbatim: line).font(.custom(FATypography.sansFace, fixedSize: 15 * k)).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .padding(.top, 50 * k)
                }
                .frame(height: 164 * k, alignment: .top)
                Spacer(minLength: 0)
                ForEach(items) { DayLine(item: $0, face: face, k: k, wide: true) }
                Spacer(minLength: 0)
                DayTalk(url: face.talk, k: k)
            }
            .padding(.top, 16 * k).padding(.bottom, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
            .background { DayGroundView(scenery: face.scenery) }
        }
        .foregroundStyle(.white)
    }
}

// MARK: Pieces

/// What this moment is for, large, with its mark when it is something to do.
private struct DayHead: View {
    let face: DayWidgetFace
    let item: YourDaySnapshot.Item?
    let k: CGFloat
    let size: CGFloat

    var body: some View {
        HStack(spacing: 9 * k) {
            if let item { DayTick(item: item, face: face, size: 36 * k, room: 44 * k) }
            VStack(alignment: .leading, spacing: 1 * k) {
                Text(verbatim: face.title).font(.custom(FATypography.displayFace, fixedSize: size * k)).lineLimit(item == nil ? 2 : 1).minimumScaleFactor(0.65).privacySensitive()
                if let sub = face.sub { Text(verbatim: sub).font(.custom(FATypography.sansFace, fixedSize: 13.5 * k)).opacity(0.92).lineLimit(1) }
            }
        }
        .frame(minHeight: 56 * k)
    }
}

/// One line of the list: its mark, its name, its hour.
private struct DayLine: View {
    let item: YourDaySnapshot.Item
    let face: DayWidgetFace
    let k: CGFloat
    /// The hour at the end of the line, else under the name.
    let wide: Bool
    var small = false

    var body: some View {
        HStack(spacing: (wide ? 12 : 9) * k) {
            DayTick(item: item, face: face, size: (small ? 25 : 29) * k, room: (small ? 34 : 44) * k)
            if wide {
                name
                Spacer(minLength: 6 * k)
                if let hour { Text(verbatim: hour).font(.custom(FATypography.sansFace, fixedSize: 14.5 * k)).opacity(0.92).lineLimit(1).fixedSize() }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    name
                    if let hour { Text(verbatim: hour).font(.custom(FATypography.sansFace, fixedSize: 12.5 * k)).opacity(0.9).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, (wide ? 14 : 0) * k).padding(.trailing, (wide ? 20 : 0) * k)
        .frame(height: (wide ? 47 : small ? 40 : 50) * k)
        .accessibilityElement(children: .contain)
    }

    private var name: some View {
        Text(verbatim: item.name).font(.custom(FATypography.sansMediumFace, fixedSize: (wide ? 17 : small ? 14.5 : 15.5) * k)).lineLimit(1).minimumScaleFactor(0.75)
            .opacity(item.done ? 0.78 : 1).privacySensitive()
    }

    private var hour: String? {
        if item.done { return String(localized: "trial.done", defaultValue: "Done") }
        if item.id == face.now.headRow?.id, let sub = face.sub { return sub }
        return item.minute.map { String(format: "%d:%02d", $0 / 60 % 24, $0 % 60) }
    }
}

/// The mark, which ticks right on the widget when it is one of the member's own actions.
private struct DayTick: View {
    let item: YourDaySnapshot.Item
    let face: DayWidgetFace
    let size: CGFloat
    let room: CGFloat

    var body: some View {
        if item.canTick {
            Button(intent: OrbiTickIntent(row: item.id, done: !item.done, day: face.day.date)) { mark.frame(width: size, height: room).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(item.done ? String(localized: "plan.a11y.done", defaultValue: "Done: \(item.name)")
                                              : String(localized: "widget.day.tick", defaultValue: "Mark \(item.name) as done"))
        } else if item.id.hasPrefix("meal-"), item.id == face.now.headRow?.id, let camera = URL(string: "functionalps://food?capture=1") {
            // The meal of the moment: its mark opens the camera.
            Link(destination: camera) { mark.frame(width: size, height: room).contentShape(Rectangle()) }
                .accessibilityLabel(String(localized: "widget.day.photo", defaultValue: "Take a picture of your meal"))
        } else {
            mark.frame(width: size, height: room)
        }
    }

    private var mark: some View {
        WidgetTaskMark(done: item.done, rush: TaskOrbMath.rush(clock: item.minute, partEnds: item.place + 60, minute: face.minute), tones: face.tones, size: size,
                       seed: Double(item.name.count % 9))
    }
}

/// One thin button in the middle: Orbi, and "Talk".
private struct DayTalk: View {
    let url: URL
    let k: CGFloat

    var body: some View {
        let size = CGSize(width: 196 * k, height: 42 * k)
        Link(destination: url) {
            KeptColours(size: size) {
                HStack(spacing: 8 * k) {
                    WidgetDayOrb(share: nil, size: 33 * k)
                    Text(String(localized: "talk.speak", defaultValue: "Talk")).font(.custom(FATypography.sansSemiboldFace, fixedSize: 16 * k)).foregroundStyle(.white)
                }
                .padding(.trailing, 8 * k)
                .frame(width: size.width, height: size.height)
                .background { OrbiGlass(dark: true) }
            }
        }
        .accessibilityLabel(String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"))
    }
}
