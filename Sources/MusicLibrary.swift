import AVFoundation
import Combine
import MediaPlayer
import UIKit

struct LibraryPlaylist: Identifiable {
    let id: UInt64
    let name: String
    let count: Int
    let cover: UIImage?
}

enum QuizError: LocalizedError {
    case permission, emptyLibrary, emptyPlaylist, noMatches, noQuestions, unavailable

    var errorDescription: String? {
        switch self {
        case .permission: return "Erlaube den Zugriff auf „Medien & Apple Music“ in den iOS-Einstellungen oder spiele die stille Demo."
        case .emptyLibrary: return "Deine Mediathek enthält keine Songs. Füge in Musik Titel oder eine Playlist zur Mediathek hinzu."
        case .emptyPlaylist: return "Diese Playlist ist leer oder wurde aus der Mediathek entfernt."
        case .noMatches: return "Kein Titel dieser Sammlung wurde in deiner Mediathek gefunden. Füge passende Titel hinzu oder wähle eine eigene Playlist."
        case .noQuestions: return "Für diese Stufe fehlen verlässliche Antworten. Probiere Experten, eine andere Playlist oder die Demo."
        case .unavailable: return "Der Song ist nicht abspielbar. Prüfe deine Verbindung oder lade den Titel in Musik herunter."
        }
    }
}

@MainActor
final class MusicLibrary: ObservableObject {
    @Published private(set) var access = MPMediaLibrary.authorizationStatus()
    @Published private(set) var playlists: [LibraryPlaylist] = []

    private var itemsByID: [UInt64: MPMediaItem] = [:]
    private var playlistsByID: [UInt64: MPMediaPlaylist] = [:]
    private var needsRefresh = true

    var statusText: String {
        switch access {
        case .authorized: return "Mediathek verbunden"
        case .notDetermined: return "Mediathekzugriff einrichten"
        case .denied: return "Mediathekzugriff verweigert"
        case .restricted: return "Mediathekzugriff eingeschränkt"
        @unknown default: return "Mediathek nicht verfügbar"
        }
    }

    var hasAccess: Bool { access == .authorized }

    func request() async {
        if access == .notDetermined {
            _ = await withCheckedContinuation { (continuation: CheckedContinuation<MPMediaLibraryAuthorizationStatus, Never>) in
                MPMediaLibrary.requestAuthorization { continuation.resume(returning: $0) }
            }
        }
        refresh()
    }

    func refresh() {
        access = MPMediaLibrary.authorizationStatus()
        needsRefresh = true
        if hasAccess {
            reload()
        } else {
            itemsByID = [:]
            playlistsByID = [:]
            playlists = []
        }
    }

    private func reload() {
        guard needsRefresh, hasAccess else { return }
        needsRefresh = false
        let allItems = MPMediaQuery.songs().items ?? []
        let allPlaylists = (MPMediaQuery.playlists().collections ?? []).compactMap { $0 as? MPMediaPlaylist }
        itemsByID = Dictionary(allItems.map { ($0.persistentID, $0) }, uniquingKeysWith: { first, _ in first })
        playlistsByID = Dictionary(allPlaylists.map { ($0.persistentID, $0) }, uniquingKeysWith: { first, _ in first })
        playlists = allPlaylists.map { playlist in
            let items = playlist.items
            let cover = items.prefix(4).compactMap { $0.artwork?.image(at: CGSize(width: 128, height: 128)) }.first
            return LibraryPlaylist(id: playlist.persistentID, name: playlist.name ?? "Unbenannte Playlist", count: items.count, cover: cover)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func item(for song: Song) -> MPMediaItem? {
        guard hasAccess, let id = song.libraryID else { return nil }
        reload()
        if let item = itemsByID[id] { return item }
        let query = MPMediaQuery.songs()
        query.addFilterPredicate(MPMediaPropertyPredicate(value: NSNumber(value: id), forProperty: MPMediaItemPropertyPersistentID))
        return query.items?.first
    }

    func songs(for source: Source) throws -> [Song] {
        if source.isDemo { return Collection.mix.songs }
        guard hasAccess else { throw QuizError.permission }
        reload()
        let mediaItems: [MPMediaItem]
        switch source {
        case .collection:
            mediaItems = Array(itemsByID.values)
            guard !mediaItems.isEmpty else { throw QuizError.emptyLibrary }
        case let .playlist(id, _):
            guard let playlist = playlistsByID[id], !playlist.items.isEmpty else { throw QuizError.emptyPlaylist }
            mediaItems = playlist.items
        case .demo:
            return []
        }

        let curated: [String: Song]?
        if case let .collection(collection) = source {
            curated = Dictionary(uniqueKeysWithValues: collection.songs.map { ($0.id, $0) })
        } else { curated = nil }

        var seen = Set<String>()
        let songs = mediaItems.sorted { lhs, rhs in
            if lhs.isCloudItem != rhs.isCloudItem { return !lhs.isCloudItem }
            return lhs.persistentID < rhs.persistentID
        }.compactMap { item -> Song? in
            guard let title = item.title, let artist = item.artist, !title.isEmpty, !artist.isEmpty else { return nil }
            let key = songKey(title: title, artist: artist)
            let canonicalKey = Self.canonicalKeys[key] ?? key
            let known = Catalog.songsByKey[canonicalKey]
            if let curated, curated[canonicalKey] == nil { return nil }
            guard seen.insert(canonicalKey).inserted else { return nil }
            itemsByID[item.persistentID] = item
            return Song(id: canonicalKey, libraryID: item.persistentID, title: known?.title ?? recordingTitle(title),
                        artist: known?.artist ?? artist, album: item.albumTitle, genre: known?.genre ?? item.genre,
                        year: known?.year, act: known?.act, duration: item.playbackDuration)
        }
        if songs.isEmpty {
            if curated != nil { throw QuizError.noMatches }
            throw QuizError.noQuestions
        }
        return songs
    }

    private static let canonicalKeys: [String: String] = [
        songKey(title: "Gangsta's Paradise", artist: "Coolio"): songKey(title: "Gangsta's Paradise", artist: "Coolio feat. L.V."),
        songKey(title: "Gangsta's Paradise (feat. L.V.)", artist: "Coolio"): songKey(title: "Gangsta's Paradise", artist: "Coolio feat. L.V."),
        songKey(title: "Gangsta's Paradise (feat. L.V.)", artist: "Coolio, L.V."): songKey(title: "Gangsta's Paradise", artist: "Coolio feat. L.V."),
        songKey(title: "Somebody That I Used to Know (feat. Kimbra)", artist: "Gotye"):
            songKey(title: "Somebody That I Used to Know", artist: "Gotye feat. Kimbra"),
        songKey(title: "Somebody That I Used to Know", artist: "Gotye"):
            songKey(title: "Somebody That I Used to Know", artist: "Gotye feat. Kimbra"),
        songKey(title: "Paint It Black", artist: "The Rolling Stones"): songKey(title: "Paint It, Black", artist: "The Rolling Stones"),
        songKey(title: "Walk This Way (feat. Aerosmith)", artist: "Run-D.M.C."): songKey(title: "Walk This Way", artist: "Run-D.M.C.")
    ]
}

@MainActor
final class MusicPlayback: ObservableObject {
    enum Status: Equatable {
        case idle, loading, playing, paused, failed, ended
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var position: TimeInterval = 0

    private lazy var player = MPMusicPlayerController.applicationMusicPlayer
    private var activeID: UInt64?
    private var token = UUID()
    private var playbackDuration: TimeInterval = 0
    private var lastProgress = Date()
    private var intentionallyPaused = false

    func start(_ item: MPMediaItem?, position: TimeInterval) {
        stop()
        guard let item else { status = .failed; return }
        status = .loading
        self.position = max(0, position)
        playbackDuration = item.playbackDuration
        lastProgress = Date()
        activeID = item.persistentID
        let currentToken = token
        player.setQueue(with: MPMediaItemCollection(items: [item]))
        player.repeatMode = .none
        player.shuffleMode = .off
        player.prepareToPlay { [weak self] error in
            let prepared = error == nil
            Task { @MainActor in
                guard let self, self.token == currentToken, self.status == .loading else { return }
                guard prepared else { self.fail(); return }
                if position > 0 { self.player.currentPlaybackTime = position }
                self.lastProgress = Date()
                self.player.play()
            }
        }
    }

    func stop() {
        token = UUID()
        if activeID != nil { player.stop() }
        activeID = nil
        intentionallyPaused = false
        status = .idle
        position = 0
    }

    func pause() {
        guard activeID != nil, status == .playing else { return }
        intentionallyPaused = true
        player.pause()
        status = .paused
    }

    func interrupt() {
        if status == .loading {
            let saved = position
            stop()
            position = saved
            status = .paused
        } else { pause() }
    }

    func resume() -> Bool {
        guard activeID != nil, status == .paused, player.nowPlayingItem?.persistentID == activeID else { return false }
        intentionallyPaused = false
        lastProgress = Date()
        status = .loading
        player.play()
        return true
    }

    private func fail() {
        if activeID != nil { player.stop() }
        activeID = nil
        status = .failed
    }

    func poll(now: Date) {
        guard let activeID, status == .loading || status == .playing || status == .paused else { return }
        if intentionallyPaused { return }
        let state = player.playbackState
        let ownsItem = player.nowPlayingItem?.persistentID == activeID
        if status == .playing, playbackDuration > 0, position >= max(0.1, playbackDuration - 2),
           !ownsItem || state == .stopped || (state == .paused && position >= playbackDuration - 0.75) {
            status = .ended
            return
        }
        if ownsItem && state == .playing {
            if status != .playing { lastProgress = now }
            status = .playing
            let time = player.currentPlaybackTime
            if time.isFinite && time >= 0 {
                if playbackDuration > 0, position >= max(0.1, playbackDuration - 2), time + 2 < position {
                    status = .ended
                    return
                }
                if abs(time - position) > 0.02 { lastProgress = now }
                position = time
                if playbackDuration > 0, time >= playbackDuration {
                    status = .ended
                    return
                }
            }
        } else if status == .playing {
            if state == .paused || state == .interrupted {
                intentionallyPaused = true
                status = .paused
                return
            }
            status = .loading
            lastProgress = now
        }
        if status != .paused, now.timeIntervalSince(lastProgress) > 18 { fail() }
    }
}
