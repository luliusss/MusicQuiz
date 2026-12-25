import Combine
import MediaPlayer
import SwiftUI

struct GameView: View {
    @ObservedObject var game: GameController
    @ObservedObject var audio: MusicPlayback
    let session: Session

    @State private var showEnd = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var heading: String {
        if session.settings.mode == .bingo { return "Analoges Bingo" }
        return "Song \(session.completed + 1) von \(session.target)"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let round = session.round {
                ScrollView {
                    VStack(spacing: 23) {
                        if session.settings.source.isDemo {
                            Label("Demo · ohne Audio", systemImage: "speaker.slash")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        if session.phase == .solution {
                            solution(round)
                        } else {
                            question(round)
                            switch session.phase {
                            case .listening: listening(round)
                            case .countdown, .ready: countdown(round)
                            default: EmptyView()
                            }
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .id(round.id)
                }
                actions
            }
        }
        .onReceive(ticker) { _ in game.tick() }
        .task(id: session.round?.id) {
            try? await Task.sleep(for: .milliseconds(260))
            if !Task.isCancelled { game.startPendingPlayback() }
        }
        .confirmationDialog("Bingo-Partie beenden?", isPresented: $showEnd, titleVisibility: .visible) {
            Button("Partie beenden", role: .destructive) { game.endBingo() }
            Button("Weiterspielen", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            Button { game.leaveGame() } label: {
                Image(systemName: "chevron.left").font(.headline)
                    .frame(width: 44, height: 44).background(Theme.surface, in: Circle())
            }
            .foregroundStyle(.white)
            .accessibilityLabel("Partie speichern und zur Startseite")

            Spacer(minLength: 4)
            Text(heading).font(.headline).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)

            Menu {
                Button { game.leaveGame() } label: { Label("Speichern und schließen", systemImage: "house") }
                if session.settings.mode == .bingo {
                    Button(role: .destructive) { showEnd = true } label: { Label("Partie beenden", systemImage: "flag.checkered") }
                }
            } label: {
                Image(systemName: "ellipsis").font(.headline)
                    .frame(width: 44, height: 44).foregroundStyle(.white)
                    .background(Theme.surface, in: Circle())
            }.accessibilityLabel("Partiemenü")
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 4)
    }

    private func question(_ round: Round) -> some View {
        VStack(spacing: 12) {
            Label(round.category.name, systemImage: round.category.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(round.category.tint)
                .padding(.horizontal, 13).padding(.vertical, 8)
                .background(round.category.tint.opacity(0.13), in: Capsule())
            Text(round.category.question)
                .font(.system(.largeTitle, design: .default, weight: .bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func listening(_ round: Round) -> some View {
        VStack(spacing: 18) {
            Cover(image: nil, symbol: session.settings.source.isDemo ? "speaker.slash" : "opticaldisc",
                  tint: round.category.tint.opacity(0.72))
                .frame(maxWidth: 218)

            if session.settings.source.isDemo {
                Text("Tippe auf „Fertig“, um die Bedenkzeit zu starten.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            } else if audio.status == .failed {
                VStack(spacing: 9) {
                    Label("Wiedergabe fehlgeschlagen", systemImage: "exclamationmark.circle")
                        .font(.headline).foregroundStyle(Theme.accent)
                    Text(QuizError.unavailable.localizedDescription)
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Song überspringen") { game.skipUnavailable() }
                        .frame(minHeight: 44)
                }
            } else {
                playbackControls(duration: round.song.duration)
            }
        }
    }

    private func playbackControls(duration: TimeInterval) -> some View {
        let position = audio.status == .idle ? session.position : audio.position
        return VStack(spacing: 14) {
            if duration > 0 {
                VStack(spacing: 7) {
                    ProgressView(value: min(position, duration), total: duration)
                        .accessibilityLabel("Wiedergabefortschritt")
                    HStack {
                        Text(time(position))
                        Spacer()
                        Text(time(duration))
                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }.frame(maxWidth: 365)
            }

            if audio.status == .loading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Song wird geladen …").font(.subheadline).foregroundStyle(.secondary)
                }.frame(minHeight: 58)
            } else {
                Button { game.togglePlayback() } label: {
                    Image(systemName: audio.status == .playing ? "pause.fill" : "play.fill")
                        .font(.title2.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(Theme.surface, in: Circle())
                        .overlay { Circle().strokeBorder(.white.opacity(0.13)) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(audio.status == .playing ? "Pausieren" : "Wiedergabe starten oder fortsetzen")
                if audio.status == .paused {
                    Text("Wiedergabe pausiert").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func countdown(_ round: Round) -> some View {
        let ready = session.phase == .ready
        let ratio = Double(game.secondsLeft) / Double(max(1, session.settings.seconds))
        return VStack(spacing: 16) {
            ZStack {
                Circle().strokeBorder(round.category.tint.opacity(0.13), lineWidth: 8)
                Circle().trim(from: 0, to: ready ? 1 : ratio)
                    .stroke(round.category.tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.33), value: game.secondsLeft)
                if ready {
                    Image(systemName: "checkmark").font(.system(size: 63, weight: .medium))
                        .foregroundStyle(round.category.tint)
                        .accessibilityHidden(true)
                } else {
                    Text("\(game.secondsLeft)")
                        .font(.system(size: 69, weight: .semibold, design: .rounded).monospacedDigit())
                        .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.26), value: game.secondsLeft)
                        .accessibilityLabel("\(game.secondsLeft) Sekunden")
                }
            }.frame(width: 170, height: 170)
                .padding(.vertical, 12)
            Text(ready ? "Zeit abgelaufen" : "Schreibt eure Antworten auf.")
                .font(.headline).multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }

    private func solution(_ round: Round) -> some View {
        VStack(spacing: 17) {
            SongCover(game: game, song: round.song).id(round.id)
                .frame(maxWidth: 224)
            VStack(spacing: 4) {
                Text(round.song.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(round.song.artist).font(.title3).foregroundStyle(.secondary)
                if let album = round.song.album, !album.isEmpty {
                    Text(album).font(.subheadline).foregroundStyle(.secondary)
                }
            }.multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 8) {
                Label(round.category.name, systemImage: round.category.symbol).font(.subheadline.weight(.semibold))
                Text(round.category.answer(for: round.song) ?? "Unbekannt")
                    .font(.system(.largeTitle, design: .default, weight: .heavy))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                if let range = round.category.answerRange(for: round.song) {
                    Text("Gültiger Antwortbereich \(range)").font(.subheadline)
                }
            }
            .foregroundStyle(round.category.tint)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(round.category.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))

            VStack(alignment: .leading, spacing: 11) {
                detail("Erscheinungsjahr", value: round.song.year.map { String($0) } ?? "Unbekannt", symbol: "calendar")
                Divider()
                detail("Jahrzehnt", value: round.song.decade ?? "Unbekannt", symbol: "square.stack")
                if let genre = round.song.genre, !genre.isEmpty {
                    Divider()
                    detail("Genre", value: genre, symbol: "music.note")
                }
            }.modifier(Panel())

            if session.settings.mode == .points { scoring }
        }
    }

    private func detail(_ name: String, value: String, symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.headline)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 30)
        }.accessibilityElement(children: .combine)
    }

    private var scoring: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Wer lag richtig?").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(session.players) { player in
                let selected = session.selected.contains(player.id)
                Button { game.select(player.id) } label: {
                    HStack {
                        Text(player.name).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? Theme.accent : .secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .padding(.horizontal, 14)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 0) {
            switch session.phase {
            case .listening:
                if audio.status == .failed && !session.settings.source.isDemo {
                    Button { game.togglePlayback() } label: { Label("Erneut versuchen", systemImage: "arrow.clockwise") }
                        .buttonStyle(PressStyle())
                } else {
                    Button { game.finishListening() } label: { Label("Fertig", systemImage: "timer") }
                        .buttonStyle(PressStyle())
                        .disabled(!canFinish)
                        .opacity(canFinish ? 1 : 0.55)
                }
            case .countdown, .results:
                EmptyView()
            case .ready:
                Button { game.reveal() } label: { Text("Lösung anzeigen") }.buttonStyle(PressStyle())
            case .solution:
                let last = session.cursor + 1 >= session.rounds.count ||
                    (session.settings.mode == .points && session.completed + 1 >= session.target)
                let title = last ? (session.settings.mode == .points ? "Ergebnis anzeigen" : "Partie abschließen") : "Nächster Song"
                Button { game.next() } label: { Label(title, systemImage: last ? "flag.checkered" : "play.fill") }
                    .buttonStyle(PressStyle())
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 22)
        .padding(.bottom, 10)
    }

    private func time(_ time: Double) -> String {
        let seconds = time.isFinite ? Int(max(0, time)) : 0
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var canFinish: Bool {
        session.settings.source.isDemo || [.playing, .paused, .ended].contains(audio.status)
    }
}

private struct SongCover: View {
    let game: GameController
    let song: Song
    @State private var artwork: UIImage?

    var body: some View {
        Cover(image: artwork)
            .task {
                artwork = game.library.item(for: song)?.artwork?.image(at: CGSize(width: 640, height: 640))
            }
    }
}

struct ResultsView: View {
    @ObservedObject var game: GameController
    let session: Session
    let onNew: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: session.settings.mode == .points ? "trophy.fill" : "flag.checkered")
                    .font(.system(size: 33, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 64, height: 64)
                    .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 7) {
                    Text(session.settings.mode == .points ? "Endstand" : "Bingo beendet")
                        .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text(session.completed == 1 ? "1 gewerteter Song" : "\(session.completed) gewertete Songs")
                        .foregroundStyle(.secondary)
                    if session.cursor > session.completed {
                        Text("\(session.cursor - session.completed) Songs übersprungen")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if session.settings.mode == .points && session.completed > 0 {
                    VStack(spacing: 10) {
                        ForEach(session.standings) { standing in
                            HStack(spacing: 12) {
                                Text("\(standing.rank).").font(.headline)
                                    .foregroundStyle(standing.rank == 1 ? Theme.accent : .secondary)
                                Text(standing.player.name).font(.headline)
                                if standing.rank == 1 {
                                    Image(systemName: "trophy.fill").foregroundStyle(Theme.accent)
                                        .accessibilityLabel("Siegerplatz")
                                }
                                Spacer(minLength: 4)
                                Text("\(standing.points) / \(session.completed)")
                                    .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                    .accessibilityLabel("\(standing.points) von \(session.completed) Punkten")
                            }.modifier(Panel()).accessibilityElement(children: .combine)
                        }
                    }
                } else if session.completed == 0 && session.cursor == session.rounds.count {
                    Text("Die Musikquelle ist erschöpft. Kein Song konnte gewertet werden.")
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 12) {
                    Button { game.prepare(session.settings) } label: { Label("Revanche", systemImage: "arrow.clockwise") }
                        .buttonStyle(PressStyle())
                    Button("Neues Spiel", action: onNew).buttonStyle(PressStyle(prominent: false))
                    Button("Zur Startseite") { game.goHomeAfterResults() }.frame(minHeight: 44)
                }
            }
            .padding(22)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .modifier(PreparationControls(game: game))
    }
}
