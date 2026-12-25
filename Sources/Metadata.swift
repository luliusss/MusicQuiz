import Foundation

actor MetadataService {
    enum LookupError: Error { case unavailable }

    struct Facts: Codable {
        let year: Int?
        let act: Act?
    }

    private struct SearchResult: Decodable { let recordings: [Recording] }

    private struct Recording: Decodable {
        let title: String
        let disambiguation: String?
        let length: Int?
        let date: String?
        let credits: [Credit]?

        enum CodingKeys: String, CodingKey {
            case title, disambiguation, length
            case date = "first-release-date"
            case credits = "artist-credit"
        }
    }

    private struct Credit: Decodable {
        let name: String
        let joinphrase: String?
        let artist: Artist
    }

    private struct Artist: Decodable {
        let id: String
        let name: String
        let type: String?
    }

    private let cacheKey = "musicQuiz.musicBrainz.v1"
    private var cache: [String: Facts] = {
        guard let data = UserDefaults.standard.data(forKey: "musicQuiz.musicBrainz.v1") else { return [:] }
        return (try? JSONDecoder().decode([String: Facts].self, from: data)) ?? [:]
    }()
    private var nextRequest = ContinuousClock.now
    private let client: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 7
        return URLSession(configuration: configuration)
    }()

    static var builtInContact: String {
        guard let contact = Bundle.main.object(forInfoDictionaryKey: "MusicBrainzContact") as? String,
              contact.hasPrefix("https://") else { return "" }
        return contact
    }

    func applyCached(to songs: [Song]) -> [Song] {
        songs.map { song in
            guard let found = cache[song.id] else { return song }
            return applying(found, to: song)
        }
    }

    func lookup(_ song: Song, contact: String) async throws -> Song {
        let title = recordingTitle(song.title)
        let query = "recording:\"\(escaped(title))\" AND (artist:\"\(escaped(song.artist))\" OR creditname:\"\(escaped(song.artist))\")"
        let results: SearchResult = try await request("recording", parameters: ["query": query, "limit": "25"], contact: contact)

        let matching = results.recordings.filter { recording in
            guard normalize(recording.title) == normalize(title), let credits = recording.credits, !credits.isEmpty else { return false }
            let name = credits.map { $0.name + ($0.joinphrase ?? "") }.joined()
            let canonicalName = credits.map { $0.artist.name + ($0.joinphrase ?? "") }.joined()
            guard normalize(name) == normalize(song.artist) || normalize(canonicalName) == normalize(song.artist) else { return false }
            let version = normalize(recording.disambiguation ?? "")
            guard !["live", "remix", "demo", "rerecording", "re recording", "karaoke", "re recorded", "remaster"].contains(where: { version.contains($0) }) else { return false }
            if song.duration > 0, let length = recording.length, abs(Double(length) / 1000 - song.duration) > 10 { return false }
            return true
        }

        let years = Set(matching.compactMap { recording -> Int? in
            guard let date = recording.date, let year = Int(date.prefix(4)), (1850...Calendar.current.component(.year, from: Date())).contains(year) else { return nil }
            return year
        })
        let year = years.count == 1 ? years.first : nil
        var act = song.act
        if act == nil, !matching.isEmpty {
            let creditLists = matching.compactMap(\.credits)
            if creditLists.allSatisfy({ $0.count > 1 }) {
                act = .group
            } else if creditLists.allSatisfy({ $0.count == 1 }),
                      let first = creditLists.first?.first?.artist,
                      creditLists.allSatisfy({ $0.first?.artist.id == first.id }) {
                var kind = first.type
                if kind == nil {
                    let artist: Artist = try await request("artist/\(first.id)", parameters: [:], contact: contact)
                    kind = artist.type
                }
                if kind == "Person" { act = .solo }
                if kind == "Group" || kind == "Orchestra" || kind == "Choir" { act = .group }
            }
        }
        let facts = Facts(year: song.year ?? year, act: act)
        if facts.year != nil || facts.act != nil {
            cache[song.id] = facts
            if let data = try? JSONEncoder().encode(cache) { UserDefaults.standard.set(data, forKey: cacheKey) }
        }
        return applying(facts, to: song)
    }

    private func applying(_ facts: Facts, to song: Song) -> Song {
        var song = song
        song.year = song.year ?? facts.year
        song.act = song.act ?? facts.act
        return song
    }

    private func escaped(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func request<T: Decodable>(_ path: String, parameters: [String: String], contact: String) async throws -> T {
        let clock = ContinuousClock()
        while clock.now < nextRequest { try await clock.sleep(until: nextRequest) }
        try Task.checkCancellation()
        nextRequest = clock.now.advanced(by: .milliseconds(1100))
        var components = URLComponents()
        components.scheme = "https"
        components.host = "musicbrainz.org"
        components.path = "/ws/2/\(path)"
        components.queryItems = [URLQueryItem(name: "fmt", value: "json")] + parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw LookupError.unavailable }
        var request = URLRequest(url: url)
        request.setValue("MusicQuiz/1.0 (\(contact))", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await client.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw LookupError.unavailable }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
