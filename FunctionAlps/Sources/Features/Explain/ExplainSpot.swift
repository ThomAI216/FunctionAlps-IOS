import SwiftUI

/// The place of the films on a page: a slim card for the first one not seen yet, a smaller line for each of the others. The film about how
/// a page works goes away once seen; all of them stay in the Profile, under "How this app works" (`ExplainShelf`).
struct ExplainSpot: View {
    let films: [ExplainFilm]
    @State private var open: ExplainFilm?
    private let seen = ExplainSeen.shared

    init(_ films: ExplainFilm...) { self.films = films }

    /// Nothing for a page that has no film.
    init(_ film: ExplainFilm?) { films = film.map { [$0] } ?? [] }

    var body: some View {
        let parts = seen.split(films)
        // A film seen to its end while it is still open keeps its place until it is closed.
        if parts.card != nil || !parts.entries.isEmpty || open != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let card = parts.card {
                    ExplainCard(film: card, onOpen: { open = card }, onDismiss: { withAnimation(.easeInOut(duration: 0.3)) { seen.finish(card) } })
                        .transition(.opacity)
                }
                ForEach(parts.entries) { film in
                    ExplainLine(film: film) { open = film }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheet(item: $open) { film in ExplainPlayer(film: film, held: held) { seen.finish(film) }.offGround() }
            #if DEBUG
            .task { if open == nil, let film = Showcase.film, films.contains(film) { open = film } }
            #endif
        }
    }

    private var held: Int? {
        #if DEBUG
        Showcase.film.map { $0.beats.count / 2 }
        #else
        nil
        #endif
    }
}

/// A slim card in the film's colour: its first picture, small and alive, beside its title and its length.
struct ExplainCard: View {
    let film: ExplainFilm
    let onOpen: () -> Void
    let onDismiss: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 4) {
                if !typeSize.isAccessibilitySize { ExplainPoster(film: film).frame(width: 104, height: 84) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(film.title).font(FATypography.display(19, relativeTo: .title3))
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                        Text(film.length).font(FATypography.sans(14, relativeTo: .subheadline))
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.leading, typeSize.isAccessibilitySize ? 20 : 0)
                // The cross stands here.
                .padding(.trailing, 46)
            }
            .frame(minHeight: 84)
            .fuelGroundCard(film.look, padding: 0, radius: 26)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(film.watch)
        .accessibilityValue(film.length)
        .accessibilityAddTraits(.isButton)
        .overlay(alignment: .trailing) {
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                    .frame(width: 46, height: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ExplainWords.dismiss)
        }
    }
}

/// The first beat once it has drawn itself: it only breathes, and rests off screen and with Reduce Motion.
private struct ExplainPoster: View {
    let film: ExplainFilm
    @State private var began = Date.now
    @State private var onScreen = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still: Double = film.timeline.still(of: 0)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !onScreen)) { context in
            let time: Double = reduceMotion ? still : still + max(0, context.date.timeIntervalSince(began))
            ExplainStage(film: film, beat: 0, time: time, wide: true)
        }
        .clipped()
        // The picture melts into the words beside it instead of being cut.
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
        .modifier(OnScreenModifier(visible: $onScreen))
    }
}

/// A film already seen: one thin line of its colour, to see it again.
struct ExplainLine: View {
    let film: ExplainFilm
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "play.fill").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                Text(film.title).font(FATypography.sans(15, .medium, relativeTo: .subheadline))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
            .frame(minHeight: 44)
            .fuelGroundCard(film.look, padding: 0, radius: 22)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(film.watch)
        .accessibilityValue(film.length)
        .accessibilityAddTraits(.isButton)
    }
}

/// All the films, one line each, in the Profile's "How this app works".
struct ExplainShelf: View {
    @State private var open: ExplainFilm?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(ExplainWords.shelf).padding(.bottom, 4)
            ForEach(ExplainFilm.allCases) { film in
                ExplainLine(film: film) { open = film }
            }
        }
        .sheet(item: $open) { film in ExplainPlayer(film: film) { ExplainSeen.shared.finish(film) } }
    }
}
