import MediaPlayer
import SwiftUI

struct ConfigurationView: View {
    @ObservedObject var game: GameController
    @State var settings: Settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    block("Spielmodus") {
                        ForEach(Mode.allCases) { mode in
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) { settings.mode = mode }
                            } label: {
                                FeatureRow(title: mode.rawValue,
                                           subtitle: mode == .bingo ? "Mit euren eigenen Bingo-Tafeln" : "Antworten auf Papier, Punkte in der App",
                                           symbol: mode == .bingo ? "square.grid.3x3" : "person.2.fill",
                                           trailing: settings.mode == mode ? "checkmark.circle.fill" : "")
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(settings.mode == mode ? .isSelected : [])
                        }
                    }

                    if settings.mode == .points {
                        players
                        block("Partielänge") {
                            Stepper("Songs: \(settings.songCount)", value: $settings.songCount, in: 1...250)
                                .modifier(Panel())
                        }
                    }

                    block("Schwierigkeit") {
                        Picker("Schwierigkeit", selection: $settings.difficulty) {
                            ForEach(Difficulty.allCases) { difficulty in Text(difficulty.rawValue).tag(difficulty) }
                        }.pickerStyle(.segmented)

                        VStack(alignment: .leading, spacing: 9) {
                            ForEach(settings.difficulty.categories, id: \.self) { category in
                                Label(category.name, systemImage: category.symbol)
                                    .font(.subheadline)
                                    .foregroundStyle(category.tint)
                            }
                        }.modifier(Panel())
                    }

                    block("Bedenkzeit") {
                        HStack(spacing: 5) {
                            ForEach([10, 15, 20, 30, 45, 60], id: \.self) { value in
                                Button { settings.seconds = value } label: {
                                    Text("\(value) s").font(.subheadline.weight(.semibold))
                                        .lineLimit(1).minimumScaleFactor(0.7)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(settings.seconds == value ? Theme.primaryButton : Theme.surface,
                                                    in: RoundedRectangle(cornerRadius: 11))
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(settings.seconds == value ? .isSelected : [])
                            }
                        }
                    }

                    block("Musikquelle") {
                        NavigationLink {
                            SourcePicker(library: game.library, source: $settings.source)
                        } label: {
                            FeatureRow(title: settings.source.name,
                                       subtitle: settings.source.isDemo ? "Spiel ohne Audiowiedergabe" : "Sammlung oder Playlist wählen",
                                       symbol: settings.source.isDemo ? "speaker.slash" : "music.note.list")
                        }.buttonStyle(.plain)
                    }

                    if let validation = settings.validation {
                        Text(validation).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button {
                        game.prepare(settings)
                    } label: {
                        Label("Spiel starten", systemImage: "play.fill")
                    }
                    .buttonStyle(PressStyle())
                    .disabled(settings.validation != nil)
                    .opacity(settings.validation == nil ? 1 : 0.55)
                }
                .padding(22)
                .frame(maxWidth: 590)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Neues Spiel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
        }
        .modifier(PreparationControls(game: game))
        .onChange(of: game.session?.round?.id) { _, _ in
            if game.showingGame { dismiss() }
        }
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var players: some View {
        block("Spieler") {
            ForEach($settings.players) { $player in
                HStack {
                    TextField("Spielername", text: $player.name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .accessibilityLabel("Name")
                    Button(role: .destructive) {
                        let id = player.id
                        settings.players.removeAll { $0.id == id }
                    } label: {
                        Image(systemName: "minus.circle.fill").frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Spieler entfernen")
                }
                .padding(.leading, 14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
            }
            Button {
                settings.players.append(Player())
            } label: {
                Label("Spieler hinzufügen", systemImage: "plus.circle")
                    .frame(minHeight: 44)
            }
        }
    }
}

private struct SourcePicker: View {
    @ObservedObject var library: MusicLibrary
    @Binding var source: Source
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section("Eigene Playlist") {
                if !library.hasAccess {
                    Button(library.statusText) {
                        if library.access == .notDetermined { Task { await library.request() } }
                        else if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } else if library.playlists.isEmpty {
                    Text("Keine Playlists in deiner Mediathek. Füge eine Playlist in Musik hinzu.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(library.playlists) { playlist in
                        Button {
                            select(.playlist(playlist.id, playlist.name))
                        } label: {
                            HStack(spacing: 12) {
                                playlistCover(playlist)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(playlist.name).foregroundStyle(.primary)
                                    Text(playlist.count == 1 ? "1 Song" : "\(playlist.count) Songs")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if case let .playlist(id, _) = source, id == playlist.id {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }.frame(minHeight: 44)
                        }.disabled(playlist.count == 0)
                    }
                }
            }

            Section {
                ForEach(Collection.allCases) { collection in
                    Button { select(.collection(collection)) } label: {
                        option(collection.rawValue, symbol: collection.symbol, selected: source == .collection(collection))
                    }
                }
            } header: {
                Text("Kuratierte Sammlungen")
            } footer: {
                Text("Die Sammlungen verwenden passende Titel aus deiner Mediathek.")
            }

            Section {
                Button { select(.demo) } label: {
                    option("Stiller Demomodus", symbol: "speaker.slash", selected: source.isDemo)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Musikquelle")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func select(_ newSource: Source) {
        source = newSource
        dismiss()
    }

    private func option(_ title: String, symbol: String, selected: Bool) -> some View {
        HStack {
            Label(title, systemImage: symbol).foregroundStyle(.primary)
            Spacer()
            if selected { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
        }.frame(minHeight: 36)
    }

    @ViewBuilder private func playlistCover(_ playlist: LibraryPlaylist) -> some View {
        Group {
            if let cover = playlist.cover {
                Image(uiImage: cover).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note.list")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(Theme.accent)
                    .background(Theme.background)
            }
        }.frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
    }
}

struct PreferencesView: View {
    @ObservedObject var game: GameController
    @ObservedObject var library: MusicLibrary
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var canEnrich: Bool { !MetadataService.builtInContact.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Musikmediathek") {
                    Label(library.statusText, systemImage: library.hasAccess ? "checkmark.circle" : "music.note.list")
                    if library.access == .notDetermined {
                        Button("Zugriff erlauben") { Task { await library.request() } }
                    } else {
                        Button("iOS-Einstellungen öffnen") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }
                Section {
                    Toggle("Songdaten mit MusicBrainz ergänzen", isOn: $game.settings.enrichMetadata)
                        .disabled(!canEnrich)
                } header: {
                    Text("Songdaten")
                } footer: {
                    Text(canEnrich ?
                         "Zur Suche werden Titel und Interpret an MusicBrainz übermittelt. Abgerufene Daten werden lokal gespeichert." :
                         "Für MusicBrainz muss beim Build eine Kontaktadresse hinterlegt sein. Kuratierte Songdaten sind offline verfügbar.")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .onChange(of: game.settings.enrichMetadata) { _, _ in game.saveSettings() }
        }
    }
}
