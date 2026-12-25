import Foundation

enum AppIdentity {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Music Quiz"
}

enum Mode: String, Codable, CaseIterable, Identifiable {
    case bingo = "Analoges Bingo"
    case points = "Digitales Punktespiel"
    var id: Self { self }
}

enum Difficulty: String, Codable, CaseIterable, Identifiable {
    case beginner = "Einsteiger"
    case expert = "Experten"
    var id: Self { self }

    var categories: [Category] {
        switch self {
        case .beginner: return [.act, .before2000, .year4, .decade, .year2]
        case .expert: return [.title, .exactYear, .artist, .decade, .year3]
        }
    }
}

enum Category: String, Codable {
    case act, before2000, year4, decade, year2, title, exactYear, artist, year3

    var name: String {
        switch self {
        case .act: return "Gruppe oder Solo"
        case .before2000: return "Vor 2000"
        case .year4: return "Erscheinungsjahr ±4"
        case .decade: return "Jahrzehnt"
        case .year2: return "Erscheinungsjahr ±2"
        case .title: return "Songtitel"
        case .exactYear: return "Exaktes Erscheinungsjahr"
        case .artist: return "Interpret"
        case .year3: return "Erscheinungsjahr ±3"
        }
    }

    var question: String {
        switch self {
        case .act: return "Hörst du eine Gruppe oder einen Soloact?"
        case .before2000: return "Ist dieser Song vor 2000 erschienen?"
        case .year4, .year2, .year3, .exactYear: return "In welchem Jahr erschien dieser Song?"
        case .decade: return "Aus welchem Jahrzehnt stammt dieser Song?"
        case .title: return "Wie heißt dieser Song?"
        case .artist: return "Von wem ist dieser Song?"
        }
    }

    var tolerance: Int {
        switch self {
        case .year4: return 4
        case .year3: return 3
        case .year2: return 2
        default: return 0
        }
    }

    func answer(for song: Song) -> String? {
        switch self {
        case .title: return song.title
        case .artist: return song.artist
        case .act: return song.act?.rawValue
        case .before2000: return song.year.map { $0 < 2000 ? "Ja" : "Nein" }
        case .decade: return song.decade
        case .exactYear, .year2, .year3, .year4: return song.year.map { String($0) }
        }
    }

    func answerRange(for song: Song) -> String? {
        guard tolerance > 0, let year = song.year else { return nil }
        return "\(year - tolerance)–\(year + tolerance)"
    }
}

enum Act: String, Codable {
    case solo = "Soloact"
    case group = "Gruppe"
}

struct Song: Codable, Identifiable {
    let id: String
    var libraryID: UInt64?
    let title: String
    let artist: String
    var album: String?
    var genre: String?
    var year: Int?
    var act: Act?
    var duration: TimeInterval = 0

    var decade: String? { year.map { "\(($0 / 10) * 10)er" } }
}

struct Player: Codable, Identifiable {
    var id = UUID()
    var name = ""
}

enum Source: Codable, Hashable {
    case collection(Collection)
    case playlist(UInt64, String)
    case demo

    var name: String {
        switch self {
        case let .collection(collection): return collection.rawValue
        case let .playlist(_, name): return name
        case .demo: return "Stiller Demomodus"
        }
    }

    var isDemo: Bool { self == .demo }
}

struct Settings: Codable {
    var mode: Mode = .bingo
    var difficulty: Difficulty = .beginner
    var seconds = 20
    var songCount = 15
    var players: [Player] = []
    var source: Source = .collection(.mix)
    var enrichMetadata = true

    var namedPlayers: [Player] {
        players.compactMap { player in
            var player = player
            player.name = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return player.name.isEmpty ? nil : player
        }
    }

    var validation: String? {
        if mode == .points && (players.isEmpty || namedPlayers.count != players.count) {
            return "Gib allen Spielern einen Namen."
        }
        if mode == .points && Set(namedPlayers.map { normalize($0.name) }).count != players.count {
            return "Vergib unterschiedliche Spielernamen."
        }
        return nil
    }
}

struct Round: Codable, Identifiable {
    var id = UUID()
    let song: Song
    let category: Category
}

enum Phase: String, Codable {
    case listening, countdown, ready, solution, results
}

struct Standing: Identifiable {
    let player: Player
    let points: Int
    let rank: Int
    var id: UUID { player.id }
}

struct Session: Codable {
    let settings: Settings
    let rounds: [Round]
    var cursor = 0
    var phase: Phase = .listening
    var deadline: Date?
    var position: TimeInterval = 0
    var selected: Set<UUID> = []
    var scores: [UUID: Int] = [:]
    var completed = 0

    var round: Round? { rounds.indices.contains(cursor) ? rounds[cursor] : nil }
    var players: [Player] { settings.mode == .points ? settings.namedPlayers : [] }
    var target: Int { min(settings.songCount, rounds.count - (cursor - completed)) }

    var standings: [Standing] {
        let sorted = players.sorted {
            let lhs = scores[$0.id, default: 0]
            let rhs = scores[$1.id, default: 0]
            return lhs == rhs ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : lhs > rhs
        }
        var previous: Int?
        var rank = 0
        return sorted.enumerated().map { index, player in
            let points = scores[player.id, default: 0]
            if points != previous { rank = index + 1 }
            previous = points
            return Standing(player: player, points: points, rank: rank)
        }
    }

    mutating func advance(scoring: Bool) {
        if scoring {
            completed += 1
            for player in players where selected.contains(player.id) {
                scores[player.id, default: 0] += 1
            }
        }
        cursor += 1
        deadline = nil
        position = 0
        selected = []
        phase = cursor == rounds.count || (settings.mode == .points && completed >= target) ? .results : .listening
    }

    static func make(settings: Settings, songs: [Song]) -> Session {
        var categoryCounts: [Category: Int] = [:]
        let rounds = songs.shuffled().compactMap { song -> Round? in
            let eligible = settings.difficulty.categories.filter { $0.answer(for: song) != nil }
            guard let category = eligible.shuffled().min(by: {
                categoryCounts[$0, default: 0] < categoryCounts[$1, default: 0]
            }) else { return nil }
            categoryCounts[category, default: 0] += 1
            return Round(song: song, category: category)
        }
        return Session(settings: settings, rounds: rounds)
    }
}

func normalize(_ text: String) -> String {
    text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
        .components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty }
        .joined(separator: " ")
}

func recordingTitle(_ title: String) -> String {
    title.replacingOccurrences(
        of: #"(?i)\s+(?:[-–—]\s*|[\[(])(?:(?:\d{4}\s+)?re-?master(?:ed)?(?:\s+\d{4})?|album version|single version|radio edit)(?:[\])])?\s*$"#,
        with: "", options: .regularExpression
    ).trimmingCharacters(in: .whitespacesAndNewlines)
}

func songKey(title: String, artist: String) -> String {
    "\(normalize(recordingTitle(title)))|\(normalize(artist))"
}

enum LocalStorage {
    private static let defaults = UserDefaults.standard
    private static let settingsKey = "musicQuiz.settings.v1"
    private static let sessionKey = "musicQuiz.session.v1"

    static func loadSettings() -> Settings { load(Settings.self, key: settingsKey) ?? Settings() }
    static func loadSession() -> Session? { load(Session.self, key: sessionKey) }
    static func saveSettings(_ settings: Settings) { save(settings, key: settingsKey) }

    static func saveSession(_ session: Session?) {
        if let session { save(session, key: sessionKey) }
        else { defaults.removeObject(forKey: sessionKey) }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private static func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}
