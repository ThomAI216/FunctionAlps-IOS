import SwiftUI

/// The fourteen days as a climb, day 1 at the foot (approved mockup, 2026-12-27). A day reached opens again; one to come shows its name.
/// Each day is the orb in its own colour (owner, 2026-12-28): scattered while it is not done, a Rubik's cube today, the weave once it is done.
struct TrialPathView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let step: CGFloat = 86
    /// The room an orb takes on the way; today's is a little larger than it.
    private static let seat: CGFloat = 56
    private static func anchor(_ day: Int) -> String { "trial.way.\(day)" }

    var body: some View {
        let current = TrialDayFace.current(dependencies) ?? 1
        let record = TrialDayFace.record(dependencies)
        let faces = (1...14).compactMap { TrialDayFace.of($0, dependencies, record: record) }
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
                    Text(TrialWords.way).font(FATypography.display(40, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
                    Text(String(localized: "trial.way.line", defaultValue: "Week 1, we get to know you. Week 2, you make it yours."))
                        .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.88)).padding(.top, 6)
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 6) { ForEach(faces, id: \.day.day) { button($0, current: current).id(Self.anchor($0.day.day)) } }.padding(.top, 20)
                    } else {
                        climb(faces, current: current).padding(.top, 26)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, FASpacing.navBarClearance)
                .steadyWidth()
                .reportsUnderClock()
            }
            .task(id: TrialDayFace.current(dependencies)) {
                // The way is climbed from its foot: today comes into view, once it is known which day it is.
                guard let current = TrialDayFace.current(dependencies) else { return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.6)) { proxy.scrollTo(Self.anchor(current), anchor: .center) }
            }
        }
        .foregroundStyle(Color.white)
        .clockVeil(dark: true)
        .background { FuelGround(.green).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { router.trialFoot = TrialTheme.start.foot }
        .task { await dependencies.trialDays.refresh() }
    }

    // MARK: The climb

    private func point(_ index: Int, width: CGFloat) -> CGPoint {
        CGPoint(x: width * (0.5 + 0.3 * CGFloat(sin(Double(index) * 1.12 + 2.4))), y: CGFloat(13 - index) * Self.step + Self.step / 2)
    }

    private func climb(_ faces: [TrialDayFace], current: Int) -> some View {
        GeometryReader { geo in
            let width = geo.size.width
            let points: [CGPoint] = (0..<14).map { point($0, width: width) }
            Canvas { context, _ in
                for leg in 0..<13 {
                    let from = points[leg], to = points[leg + 1]
                    let walked = leg + 1 < current
                    for dot in 1..<9 {
                        let u = CGFloat(dot) / 9, e = u * u * (3 - 2 * u), size: CGFloat = walked ? 3.6 : 2.6
                        let at = CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * u)
                        // The dots stop at the marks.
                        guard hypot(at.x - from.x, at.y - from.y) > (leg + 1 == current ? 40 : 32), hypot(at.x - to.x, at.y - to.y) > (leg + 2 == current ? 40 : 32) else { continue }
                        context.fill(Path(ellipseIn: CGRect(x: at.x - size / 2, y: at.y - size / 2, width: size, height: size)), with: .color(Color.white.opacity(walked ? 0.95 : 0.4)))
                    }
                }
            }
            .accessibilityHidden(true)
            ForEach(faces, id: \.day.day) { face in
                let at = points[face.day.day - 1]
                let left = at.x > width / 2
                // The mark stands on the way and the name beside it, on the side with room.
                let room = (left ? at.x : width - at.x) + Self.seat / 2
                button(face, current: current, left: left)
                    .frame(width: room, alignment: left ? .trailing : .leading)
                    .position(x: left ? room / 2 : width - room / 2, y: at.y)
            }
        }
        .frame(height: Self.step * 14)
        // A placed mark takes the whole climb as its frame, so the page scrolls to these rows instead.
        .background {
            VStack(spacing: 0) { ForEach((1...14).reversed(), id: \.self) { Color.clear.frame(height: Self.step).id(Self.anchor($0)) } }
        }
    }

    @ViewBuilder
    private func button(_ face: TrialDayFace, current: Int, left: Bool = false) -> some View {
        let number = face.day.day
        let reached = number <= current
        let label = HStack(spacing: 14) {
            if left { name(face, today: number == current, left: true).opacity(reached ? 1 : 0.8) }
            mark(face, current: current)
            if !left { name(face, today: number == current, left: false).opacity(reached ? 1 : 0.8) }
        }
        .contentShape(Rectangle())
        Group {
            if reached { NavigationLink(value: Route.trialDay(number)) { label }.buttonStyle(.plain) } else { label }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TrialWords.dayOf(number) + ", " + face.name)
        .accessibilityValue(!reached ? String(localized: "trial.later", defaultValue: "Opens on day \(number)")
                            : face.progress.isWhole ? String(localized: "trial.done", defaultValue: "Done") : String(localized: "trial.open", defaultValue: "To do"))
        .accessibilityAddTraits(reached ? .isButton : [])
    }

    private func name(_ face: TrialDayFace, today: Bool, left: Bool) -> some View {
        VStack(alignment: left ? .trailing : .leading, spacing: 0) {
            Text(String(localized: "trial.way.day", defaultValue: "Day \(face.day.day)"))
                .font(FATypography.sans(13, .medium, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.85))
            Text(face.name)
                .font(today ? FATypography.display(27, relativeTo: .title2) : FATypography.sans(17, .medium, relativeTo: .body))
        }
        .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
    }

    private func mark(_ face: TrialDayFace, current: Int) -> some View {
        let today = face.day.day == current
        let colour = face.theme.dot
        return OrbiGlobe(mode: .trialDay(face.day.day, current: current, whole: face.progress.isWhole), size: today ? 66 : 54,
                         tone: .color(colour), points: .small, ahead: Double(face.day.day) * 11)
            .background {
                if today { Circle().fill(RadialGradient(colors: [colour.opacity(0.4), colour.opacity(0)], center: .center, startRadius: 6, endRadius: 56)).frame(width: 112, height: 112) }
            }
            .frame(width: Self.seat, height: Self.seat)
    }
}

extension OrbiGlobeMode {
    /// The orb of a day of the trial: the weave once the whole day is done, the cube while it is today, scattered otherwise.
    static func trialDay(_ day: Int, current: Int, whole: Bool) -> OrbiGlobeMode {
        if day > current { return .scattered }
        if whole { return .wave }
        return day == current ? .solving : .scattered
    }
}
