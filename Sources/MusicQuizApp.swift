import AVFoundation
import Combine
import SwiftUI

@main
struct MusicQuizApp: App {
    @StateObject private var game = GameController()
    @Environment(\.scenePhase) private var scene

    var body: some Scene {
        WindowGroup {
            RootView(game: game, library: game.library)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .onChange(of: scene, initial: true) { _, value in
                    game.applicationActive(value == .active)
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
                    let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                    if type == AVAudioSession.InterruptionType.began.rawValue { game.interrupted() }
                }
        }
    }
}

private struct RootView: View {
    @ObservedObject var game: GameController
    @ObservedObject var library: MusicLibrary
    @State private var configuration = false
    @State private var preferences = false
    @State private var replaceGame = false
    @State private var selection: Source?
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if game.showingGame, let session = game.session {
                if session.phase == .results {
                    ResultsView(game: game, session: session) { openConfiguration() }
                } else {
                    GameView(game: game, audio: game.audio, session: session)
                }
            } else {
                home
            }
        }
        .sheet(isPresented: $configuration) {
            ConfigurationView(game: game, settings: configuredSettings)
                .interactiveDismissDisabled(game.preparing)
        }
        .sheet(isPresented: $preferences) {
            PreferencesView(game: game, library: library)
        }
        .confirmationDialog("Laufende Partie ersetzen?", isPresented: $replaceGame, titleVisibility: .visible) {
            Button("Neues Spiel einrichten", role: .destructive) { configuration = true }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Dein Spielstand wird ersetzt, sobald die neue Partie startet.")
        }
    }

    private var configuredSettings: Settings {
        var settings = game.settings
        if let selection { settings.source = selection }
        return settings
    }

    private func openConfiguration(_ source: Source? = nil) {
        selection = source
        if let session = game.session, session.phase != .results { replaceGame = true }
        else { configuration = true }
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    Image(systemName: "music.note")
                        .font(.system(size: 30, weight: .bold))
                        .frame(width: 62, height: 62)
                        .foregroundStyle(.white)
                        .background(Theme.primaryButton, in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityHidden(true)
                    Spacer()
                    Button { preferences = true } label: {
                        Image(systemName: "gearshape")
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Theme.surface, in: Circle())
                    }
                    .accessibilityLabel("Einstellungen")
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(AppIdentity.name).font(.system(.largeTitle, design: .default, weight: .heavy))
                        .accessibilityAddTraits(.isHeader)
                    Text("Das Musikquiz").font(.title3).foregroundStyle(.secondary)
                }

                VStack(spacing: 12) {
                    if let session = game.session {
                        Button { game.resumeGame() } label: {
                            FeatureRow(title: session.phase == .results ? "Ergebnis ansehen" : "Spiel fortsetzen",
                                       subtitle: session.settings.source.name, symbol: "arrow.clockwise")
                        }.buttonStyle(.plain)
                    }

                    Button { openConfiguration(.collection(.mix)) } label: {
                        FeatureRow(title: "Kuratierte Sammlungen", subtitle: "Hits nach Genres und Jahrzehnten", symbol: "shuffle")
                    }.buttonStyle(.plain)

                    Button { openConfiguration() } label: {
                        Label("Neues Spiel", systemImage: "play.fill")
                    }.buttonStyle(PressStyle())
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Schnellauswahl").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    HStack(spacing: 8) {
                        ForEach([Collection.rock, .pop, .metal, .eighties]) { collection in
                            Button { openConfiguration(.collection(collection)) } label: {
                                VStack(spacing: 11) {
                                    Image(systemName: collection.symbol)
                                        .font(.title2)
                                        .foregroundStyle(Theme.accent)
                                        .accessibilityHidden(true)
                                    Text(collection == .eighties ? "80er" : collection.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                }
                                .frame(maxWidth: .infinity, minHeight: 83)
                                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                            }.buttonStyle(.plain)
                        }
                    }
                }

                Button { openConfiguration(.demo) } label: {
                    FeatureRow(title: "Stiller Demomodus", subtitle: "Den Spielablauf ohne Audio ausprobieren", symbol: "speaker.slash")
                }.buttonStyle(.plain)

                Button {
                    if library.hasAccess { preferences = true }
                    else if library.access == .notDetermined { Task { await library.request() } }
                    else if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label(library.statusText, systemImage: library.hasAccess ? "checkmark.circle.fill" : "music.note.list")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(library.hasAccess ? Color.green : .secondary)
                        .frame(minHeight: 44)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            .frame(maxWidth: 590)
            .frame(maxWidth: .infinity)
        }
    }
}
