import AVFoundation
import Combine
import UIKit

@MainActor
final class GameController: ObservableObject {
    @Published var settings = LocalStorage.loadSettings()
    @Published private(set) var session = LocalStorage.loadSession()
    @Published private(set) var secondsLeft = 0
    @Published private(set) var preparing = false
    @Published private(set) var preparationText = ""
    @Published var message: String?
    @Published var shortened: Session?
    @Published private(set) var showingGame = false

    let library = MusicLibrary()
    let audio = MusicPlayback()
    private let metadata = MetadataService()
    private var preparation: Task<Void, Never>?
    private var preparationID = UUID()
    private var isActive = false
    private var lastSave = Date.distantPast
    private var needsPlayback = false

    init() {
        updateCountdown(now: Date(), feedback: false)
    }

    func saveSettings() { LocalStorage.saveSettings(settings) }

    func prepare(_ configuration: Settings) {
        cancelPreparation()
        guard configuration.validation == nil else { message = configuration.validation; return }
        let id = UUID()
        preparationID = id
        preparing = true
        preparationText = "Musikquelle wird vorbereitet …"
        preparation = Task { [weak self] in
            guard let self else { return }
            defer { if self.preparationID == id { self.preparing = false } }
            do {
                if !configuration.source.isDemo { self.library.refresh() }
                var songs = try self.library.songs(for: configuration.source)
                songs = await self.metadata.applyCached(to: songs.shuffled())
                try Task.checkCancellation()
                let contact = MetadataService.builtInContact
                var offline = false
                if !configuration.source.isDemo && configuration.enrichMetadata && !contact.isEmpty {
                    let candidates = songs.indices.filter { songs[$0].year == nil || songs[$0].act == nil }.prefix(10)
                    for (offset, index) in candidates.enumerated() {
                        self.preparationText = "Songdaten werden ergänzt (\(offset + 1)/\(candidates.count)) …"
                        do {
                            songs[index] = try await self.metadata.lookup(songs[index], contact: contact)
                        } catch {
                            try Task.checkCancellation()
                            offline = true
                            break
                        }
                    }
                }
                try Task.checkCancellation()
                let session = Session.make(settings: configuration, songs: songs)
                guard !session.rounds.isEmpty else {
                    if offline {
                        self.message = "MusicBrainz ist gerade nicht erreichbar und lokal fehlen passende Antworten. Versuche es erneut oder wähle eine andere Quelle."
                        return
                    }
                    throw QuizError.noQuestions
                }
                if configuration.mode == .points && session.rounds.count < configuration.songCount {
                    self.shortened = session
                } else {
                    self.begin(session)
                }
            } catch is CancellationError {
                return
            } catch {
                if self.preparationID == id { self.message = error.localizedDescription }
            }
        }
    }

    func cancelPreparation() {
        preparationID = UUID()
        preparation?.cancel()
        preparation = nil
        preparing = false
    }

    func begin(_ newSession: Session) {
        settings = newSession.settings
        setupFirstRound(newSession)
        saveSettings()
    }

    private func setupFirstRound(_ newSession: Session) {
        set(newSession)
        showingGame = true
        UIApplication.shared.isIdleTimerDisabled = isActive
        schedulePlayback()
        feedback()
    }

    func resumeGame() {
        guard let session else { return }
        showingGame = true
        UIApplication.shared.isIdleTimerDisabled = session.phase != .results && isActive
        updateCountdown(now: Date(), feedback: false)
    }

    func leaveGame() {
        rememberPosition()
        needsPlayback = false
        audio.stop()
        showingGame = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func endBingo() {
        guard var session, session.settings.mode == .bingo else { return }
        needsPlayback = false
        audio.stop()
        session.phase = .results
        session.deadline = nil
        set(session)
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func goHomeAfterResults() {
        leaveGame()
        set(nil)
    }

    func applicationActive(_ active: Bool) {
        isActive = active
        UIApplication.shared.isIdleTimerDisabled = active && showingGame && session?.phase != .results
        if active {
            library.refresh()
            updateCountdown(now: Date(), feedback: false)
        } else {
            interrupted()
        }
    }

    func interrupted() {
        if showingGame && session?.phase == .listening {
            needsPlayback = false
            rememberPosition()
            audio.interrupt()
        }
    }

    func tick() {
        guard showingGame, isActive else { return }
        let now = Date()
        if session?.phase == .countdown {
            updateCountdown(now: now, feedback: true)
        } else if let session, session.phase == .listening, !session.settings.source.isDemo {
            audio.poll(now: now)
            if audio.status == .ended { finishListening() }
            else if audio.status == .playing && now.timeIntervalSince(lastSave) >= 5 { rememberPosition() }
        }
    }

    func startPendingPlayback() {
        guard needsPlayback, showingGame, isActive else { return }
        needsPlayback = false
        if let song = session?.round?.song { audio.start(library.item(for: song), position: 0) }
    }

    private func schedulePlayback() {
        needsPlayback = session?.settings.source.isDemo == false && session?.phase == .listening
    }

    func togglePlayback() {
        guard let session, session.phase == .listening, !session.settings.source.isDemo,
              let song = session.round?.song else { return }
        needsPlayback = false
        if audio.status == .playing {
            audio.pause()
            rememberPosition()
        } else if audio.status != .loading && !audio.resume() {
            audio.start(library.item(for: song), position: max(audio.position, session.position))
        }
    }

    func finishListening() {
        guard var session, session.phase == .listening,
              session.settings.source.isDemo || [.playing, .paused, .ended].contains(audio.status) else { return }
        needsPlayback = false
        audio.stop()
        session.phase = .countdown
        session.deadline = Date().addingTimeInterval(Double(session.settings.seconds))
        secondsLeft = session.settings.seconds
        set(session)
        feedback()
    }

    func skipUnavailable() {
        guard var session, session.phase == .listening, audio.status == .failed else { return }
        advance(&session, scoring: false)
    }

    func reveal() {
        guard var session, session.phase == .ready else { return }
        session.phase = .solution
        set(session)
        feedback()
    }

    func select(_ player: UUID) {
        guard var session, session.phase == .solution, session.players.contains(where: { $0.id == player }) else { return }
        if session.selected.remove(player) == nil { session.selected.insert(player) }
        set(session)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func next() {
        guard var session, session.phase == .solution else { return }
        advance(&session, scoring: true)
    }

    private func advance(_ session: inout Session, scoring: Bool) {
        audio.stop()
        session.advance(scoring: scoring)
        set(session)
        schedulePlayback()
        if session.phase == .results { UIApplication.shared.isIdleTimerDisabled = false }
        feedback()
    }

    private func updateCountdown(now: Date, feedback shouldNotify: Bool) {
        guard var session, session.phase == .countdown else { return }
        let remaining = max(0, Int(ceil(session.deadline?.timeIntervalSince(now) ?? 0)))
        if secondsLeft != remaining { secondsLeft = remaining }
        if remaining == 0 {
            session.phase = .ready
            session.deadline = nil
            set(session)
            if shouldNotify { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
    }

    private func rememberPosition() {
        guard var session, session.phase == .listening, audio.status == .playing || audio.status == .paused else { return }
        session.position = audio.position
        set(session)
        lastSave = Date()
    }

    private func set(_ newValue: Session?) {
        session = newValue
        LocalStorage.saveSession(newValue)
    }

    private func feedback() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
}
