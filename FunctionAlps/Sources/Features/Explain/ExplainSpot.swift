import SwiftUI

/// The place of the films on a page: a wide card for the first one not seen yet, a small entry for each of the others.
struct ExplainSpot: View {
    let films: [ExplainFilm]
    @State private var open: ExplainFilm?
    private let seen = ExplainSeen.shared

    init(_ films: ExplainFilm...) { self.films = films }

    /// Nothing for a page that has no film.
    init(_ film: ExplainFilm?) { films = film.map { [$0] } ?? [] }

    var body: some View {
        let parts = seen.split(films)
        if !films.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if let card = parts.card {
                    ExplainCard(film: card, onOpen: { open = card }, onDismiss: { withAnimation(.easeInOut(duration: 0.3)) { seen.finish(card) } })
                        .transition(.opacity)
                }
                ForEach(parts.entries) { film in
                    ExplainEntry(film: film) { open = film }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheet(item: $open) { film in ExplainPlayer(film: film, held: held) { seen.finish(film) } }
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

/// The film's first picture, alive, over its title and its length.
struct ExplainCard: View {
    let film: ExplainFilm
    let onOpen: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                ExplainPoster(film: film).frame(height: 176)
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(film.title).font(FATypography.display(25, relativeTo: .title2))
                        Text(film.length).font(FATypography.sans(15, relativeTo: .subheadline))
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "play.fill").font(.system(size: 17, weight: .semibold))
                        .frame(width: 48, height: 48)
                        .background(Color.white.opacity(0.18), in: Circle())
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .fuelGroundCard(film.look, padding: 0, radius: 36)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(film.watch)
        .accessibilityValue(film.length)
        .accessibilityAddTraits(.isButton)
        .overlay(alignment: .topTrailing) {
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color(hex: 0x14202A, opacity: 0.4), in: Circle())
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(6)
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
        // The picture melts into the words under it instead of being cut.
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        .modifier(OnScreenModifier(visible: $onScreen))
    }
}

/// The small way back to a film.
private struct ExplainEntry: View {
    let film: ExplainFilm
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "play.circle").font(.system(size: 18)).accessibilityHidden(true)
                Text(film.watch).font(FATypography.sans(15, .medium, relativeTo: .subheadline))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(HomeTheme.day.ink2)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
