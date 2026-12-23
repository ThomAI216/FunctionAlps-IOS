import SwiftUI

/// While a meal is being read (owner, 2026-12-23: another style): the moving green of the food pages, the plate in a circle with a slow
/// light turning around it, the two real steps, and something to read meanwhile. When the portions need a look, it asks on the cream sheet.
struct AnalysingView: View {
    @Bindable var model: CaptureViewModel
    let onFinish: () -> Void
    @State private var tips: [MealTip] = []
    @State private var tipIndex = 0

    private var photo: UIImage? { model.request.input.photos.first.flatMap(UIImage.init(data:)) }
    private var isPhoto: Bool { !model.request.input.photos.isEmpty }
    private var done: Bool { model.status == .complete || model.status == .pricing }
    private var review: PhotoReviewModel? { model.isReviewing ? model.review : nil }

    var body: some View {
        Group {
            if let review { reviewScreen(review) } else { waiting }
        }
        .overlay(alignment: .topTrailing) { close(onDeep: review == nil) }
        .onAppear {
            guard tips.isEmpty else { return }
            tips = MealTips.select(dayPart: .current(hour: Calendar.current.component(.hour, from: Date())))
            tipIndex = tips.isEmpty ? 0 : Int.random(in: 0..<tips.count)
        }
    }

    private func close(onDeep: Bool) -> some View {
        Button(action: onFinish) {
            Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink)
                .frame(width: 44, height: 44)
                .background(onDeep ? Color.white.opacity(0.16) : HomeTheme.day.chip, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 16).padding(.top, 10)
        .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
    }

    // MARK: Waiting

    private var waiting: some View {
        GeometryReader { geo in
            let side = min(geo.size.width - 72, geo.size.height * 0.42)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 26) {
                    plate(side)
                    Text(title)
                        .font(FATypography.display(34, relativeTo: .largeTitle))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !isPhoto, let words = model.request.input.trimmedDescription {
                        Text(verbatim: "“\(words)”").font(FATypography.sans(17, relativeTo: .body))
                            .multilineTextAlignment(.center)
                            .lineLimit(4).minimumScaleFactor(0.8)
                            .padding(.top, -14)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(steps, id: \.label) { stepRow($0) }
                    }
                    below
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 24)
                .padding(.top, 64)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
        }
        .background { FuelGround(.green).ignoresSafeArea() }
    }

    private func plate(_ side: CGFloat) -> some View {
        ZStack {
            AnalysingRing(done: done)
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: side - 52, height: side - 52)
                    .clipShape(Circle())
            } else {
                MealArt(input: described, style: .plate)
                    .frame(width: side - 40, height: side - 40)
            }
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isPhoto ? String(localized: "capture.photo.a11y", defaultValue: "Your meal photo") : model.request.input.trimmedDescription ?? "")
    }

    /// The member's words until the foods are known, then the foods themselves.
    private var described: MealArtInput {
        let found = MealArtInput(meal: model.latest)
        return found.foods.isEmpty ? MealArtInput(words: model.request.input.trimmedDescription ?? "") : found
    }

    private var title: String {
        isPhoto
            ? (done ? String(localized: "capture.reading", defaultValue: "Your plate, read.") : String(localized: "capture.scanning.plate", defaultValue: "Scanning your plate…"))
            : (done ? String(localized: "capture.reading.text.done", defaultValue: "Got it · your meal.") : String(localized: "capture.reading.text", defaultValue: "Reading your meal…"))
    }

    /// Each step is bound to a real pipeline state written by the server: the model identifies, the resolver prices.
    private struct Step { let label: String; let activeAt: [MealLog.AnalysisStatus]; let doneAt: [MealLog.AnalysisStatus] }
    private var steps: [Step] {
        [
            Step(label: isPhoto ? String(localized: "capture.step.readingPlate", defaultValue: "Reading your plate") : String(localized: "capture.step.readingWords", defaultValue: "Reading your description"),
                 activeAt: [.queued, .identifying], doneAt: [.pricing, .complete]),
            Step(label: String(localized: "capture.step.nutrition", defaultValue: "Looking up nutrition"), activeAt: [.pricing], doneAt: [.complete]),
        ]
    }

    private enum StepState { case done, active, pending }
    private func state(_ step: Step) -> StepState {
        guard let status = model.status else { return step.label == steps[0].label ? .active : .pending }
        if step.doneAt.contains(status) { return .done }
        if step.activeAt.contains(status) { return .active }
        return .pending
    }

    private func stepRow(_ step: Step) -> some View {
        let s = state(step)
        return HStack(spacing: 12) {
            ZStack {
                Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.4)
                if s == .done {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                } else if s == .active {
                    Circle().fill(Color.white).frame(width: 8, height: 8)
                }
            }
            .frame(width: 24, height: 24)
            Text(step.label).font(FATypography.sans(16, s == .active ? .semibold : .regular, relativeTo: .body))
        }
        .opacity(s == .pending ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(s == .done ? .isSelected : [])
    }

    @ViewBuilder private var below: some View {
        if case .stillWorking = model.phase {
            VStack(spacing: 14) {
                Text(String(localized: "capture.slow.title", defaultValue: "Still working on it"))
                    .font(FATypography.sans(18, .semibold, relativeTo: .headline))
                Text(String(localized: "capture.slow.message", defaultValue: "Your meal is saved. The analysis finishes in the background and shows up in your list."))
                    .font(FATypography.sans(16, relativeTo: .body))
                FuelButton(title: String(localized: "action.done", defaultValue: "Done"), onDeep: true, action: onFinish)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        } else if case .failed(let error) = model.phase {
            VStack(spacing: 14) {
                Text(String(localized: "capture.failed.title", defaultValue: "Couldn't save this meal"))
                    .font(FATypography.sans(18, .semibold, relativeTo: .headline))
                Text(error.userMessage).font(FATypography.sans(16, relativeTo: .body))
                FuelButton(title: String(localized: "action.tryAgain", defaultValue: "Try again"), onDeep: true) { model.restart() }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        } else if !tips.isEmpty {
            tip(tips[tipIndex % tips.count])
        }
    }

    /// Something to read, on the colour itself. A tap brings the next one.
    private func tip(_ tip: MealTip) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.5)) { tipIndex = (tipIndex + 1) % max(1, tips.count) } } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(tip.kind.label).font(FATypography.sans(14, relativeTo: .footnote))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
                }
                Text(tip.text).font(FATypography.display(20, relativeTo: .title3)).lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(tipIndex)
                    .transition(.opacity)
            }
            .padding(.top, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.3)).frame(height: 0.7) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "capture.tip.next", defaultValue: "Next tip"))
    }

    // MARK: The portions need a look

    private func reviewScreen(_ review: PhotoReviewModel) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                if let photo {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: 168, height: 168)
                        .clipShape(Circle())
                        .padding(12)
                        .overlay { Circle().strokeBorder(HomeTheme.day.green.opacity(0.35), lineWidth: 1) }
                        .accessibilityLabel(String(localized: "capture.photo.a11y", defaultValue: "Your meal photo"))
                }
                PhotoPortionReviewCard(model: review) { model.confirmReview() }
            }
            .padding(.horizontal, 16)
            .padding(.top, 40)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .fuelSheet()
    }
}

/// A circle of fine white ticks with one light going slowly around it; read, the whole circle is lit. It never shows a percentage:
/// nobody knows one.
private struct AnalysingRing: View {
    let done: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private static let ticks = 96

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || done || scenePhase != .active)) { timeline in
            let turn: Double = (timeline.date.timeIntervalSinceReferenceDate / 5).truncatingRemainder(dividingBy: 1)
            Canvas { context, size in draw(&context, size, turn) }
        }
        .animation(.easeInOut(duration: 0.8), value: done)
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, _ turn: Double) {
        let middle = Double(min(size.width, size.height)) / 2
        for index in 0..<Self.ticks {
            let place = Double(index) / Double(Self.ticks)
            // How far behind the light this tick stands, 0 (just lit) to 1.
            let behind: Double = (turn - place + 1).truncatingRemainder(dividingBy: 1)
            let glow: Double = done || reduceMotion ? 1 : max(0, 1 - behind / 0.45)
            let angle = place * 2 * Double.pi - Double.pi / 2
            let inner: Double = middle - 13 - 4 * glow
            let outer: Double = middle - 2
            var path = Path()
            path.move(to: CGPoint(x: middle + cos(angle) * inner, y: middle + sin(angle) * inner))
            path.addLine(to: CGPoint(x: middle + cos(angle) * outer, y: middle + sin(angle) * outer))
            context.stroke(path, with: .color(.white.opacity(0.28 + 0.72 * glow)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
    }
}
