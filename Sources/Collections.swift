import Foundation

enum Collection: String, Codable, CaseIterable, Identifiable {
    case mix = "Alles gemischt"
    case rock = "Rock"
    case classic = "Classic Rock"
    case pop = "Pop"
    case metal = "Metal"
    case schlager = "Schlager"
    case hipHop = "Hip-Hop"
    case dance = "Dance"
    case german = "Deutsche Hits"
    case oneHit = "One-Hit-Wonder"
    case sixties = "1960er"
    case seventies = "1970er"
    case eighties = "1980er"
    case nineties = "1990er"
    case aughts = "2000er"
    case tens = "2010er"
    case twenties = "2020er"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .mix: return "shuffle"
        case .rock, .classic: return "guitars"
        case .pop: return "sparkles"
        case .metal: return "bolt.fill"
        case .schlager: return "heart.fill"
        case .hipHop: return "mic.fill"
        case .dance: return "waveform"
        case .german: return "music.mic"
        case .oneHit: return "star.fill"
        default: return "opticaldisc"
        }
    }

    var songs: [Song] {
        Catalog.entries.filter { entry in
            self == .mix || entry.tags.contains(rawValue) || entry.song.decade == rawValue
        }.map(\.song)
    }
}

enum Catalog {
    struct Entry {
        let song: Song
        let tags: Set<String>
    }

    static let entries: [Entry] = {
        guard let url = Bundle.main.url(forResource: "Collections", withExtension: "tsv"),
              let file = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return file.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: "\t").map(String.init)
            guard fields.count == 6, let year = Int(fields[2]), let act = Act(rawValue: fields[3]) else { return nil }
            let key = songKey(title: fields[0], artist: fields[1])
            let song = Song(id: key, title: fields[0], artist: fields[1], genre: fields[4], year: year, act: act)
            return Entry(song: song, tags: Set(fields[5].split(separator: "|").map(String.init)))
        }
    }()

    static let songsByKey = Dictionary(entries.map { ($0.song.id, $0.song) }, uniquingKeysWith: { first, _ in first })
}
