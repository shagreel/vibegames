import Combine
import FirebaseDatabase
import Foundation
import UIKit

/// A picture in front of a guesser.
struct DoodleCurrentGuess: Equatable {
    let wordIndex: Int
    let artist: String
}

/// One drawing in the end-of-game gallery.
struct DoodleGalleryItem: Identifiable {
    let id: String
    let wordIndex: Int
    let word: String
    let artistID: String
    let artistName: String
    let guesserID: String
    let guesserName: String
    let guess: String
    let correct: Bool
    let image: UIImage?
}

/// What happened when a guess was sent.
struct DoodleGuessResult: Equatable {
    let correct: Bool
    let word: String
    let artistName: String
    let artistIsMe: Bool
    let guesserPoint: Int
    let artistPoint: Int
}

/// Drives one room of Vibe Doodle.
///
/// The drawing phase is measured against the database's clock, so every phone
/// changes word at the same moment. The guessing phase is independent: each
/// player works through their own fifteen pictures and the ranking appears when
/// all of them are done.
@MainActor
final class VibeDoodleModel: ObservableObject {

    enum Session: Equatable {
        case lobby
        case shared(gameID: String, isHost: Bool)
    }

    // MARK: Published

    @Published private(set) var session: Session = .lobby
    @Published private(set) var playerName: String = PlayerIdentity.name ?? ""
    @Published private(set) var hasName: Bool = PlayerIdentity.name?.isEmpty == false

    @Published private(set) var snapshot = DoodleSnapshot()
    @Published private(set) var words: [String] = []
    @Published private(set) var plan: DoodlePlan?

    /// The word on screen during the drawing phase. It is kept through the
    /// one-second pause, while the canvas is locked and the STOP cue is up.
    @Published private(set) var activeWordIndex: Int?
    @Published private(set) var isDrawingWindow = false
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var breakRemaining = 0
    @Published private(set) var isWaitingForStroke = false
    @Published private(set) var savedCount = 0
    @Published private(set) var isFinishingDrawing = false
    @Published private(set) var drawingPhaseComplete = false

    @Published private(set) var currentGuess: DoodleCurrentGuess?
    @Published private(set) var currentImage: UIImage?
    @Published private(set) var currentDrawingIsBlank = false
    @Published private(set) var isLoadingDrawing = false
    @Published var guessText = ""
    @Published private(set) var guessResult: DoodleGuessResult?
    @Published private(set) var isSubmittingGuess = false
    @Published private(set) var results: [DoodleStanding] = []
    @Published private(set) var resultsReady = false
    @Published private(set) var isRestarting = false
    @Published private(set) var isSettingDrawTime = false
    @Published private(set) var galleryItems: [DoodleGalleryItem] = []
    @Published private(set) var isLoadingGallery = false
    @Published private(set) var galleryError: String?

    @Published var errorMessage: String?

    /// The canvas is owned here because the clock, not the view, decides when a
    /// word ends and has to read it.
    let canvas = DoodleCanvasController()

    // MARK: Private

    private let service = DoodleService.shared
    private var observation: DoodleObservation?
    private var offsetHandle: DatabaseHandle?
    private var serverOffset: TimeInterval = 0

    private var currentSeed: UInt32?
    private var drawingTask: Task<Void, Never>?
    private var drawingStartedAt: Date?
    /// The server offset is sampled once when the drawing clock starts. Live
    /// updates from Firebase can jitter by a few milliseconds, and a backward
    /// step at a word boundary used to put the clock back into a word whose
    /// canvas had just been locked.
    private var drawingClockOffset: TimeInterval = 0
    /// A word whose clock has run out while the player is still holding a
    /// stroke. The round waits for the finger to lift rather than throwing the
    /// stroke away; this offset gives the rest of the round back afterwards.
    private var captureHoldWord: Int?
    private var localElapsedOffset: TimeInterval = 0
    private var uploadTasks: [Int: Task<Void, Never>] = [:]
    private var finishedWords: Set<Int> = []
    private var savedWords: Set<Int> = []
    private var capturedDrawings: [Int: DoodleDrawing] = [:]
    private var lastBeepSecond = 4
    private var isMarkingDrawingDone = false
    private var drawingFinished = false
    private var finishTask: Task<Void, Never>?
    private var didMarkGuessingDone = false
    private var localCompleted: Set<Int> = []
    private var loadToken = UUID()
    private var didLogStart = false
    private var didLogFinish = false

    // MARK: Derived

    var isShared: Bool {
        if case .shared = session { return true }
        return false
    }

    var sharedGameID: String? {
        if case .shared(let id, _) = session { return id }
        return nil
    }

    var phase: DoodlePhase { snapshot.phase }

    var drawSeconds: Int { snapshot.drawSeconds }

    var canChangeDrawTime: Bool {
        isHost && phase == .lobby && !isSettingDrawTime
    }

    var myShortID: String? {
        guard let gameID = sharedGameID else { return nil }
        return DoodleService.shortID(playerID: PlayerIdentity.id, gameID: gameID)
    }

    var isHost: Bool {
        if let host = snapshot.host, let me = myShortID { return host == me }
        if case .shared(_, let isHost) = session { return isHost }
        return false
    }

    var players: [DoodlePlayer] {
        snapshot.players.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    var playerCount: Int { snapshot.playerCount }

    var currentWord: String? {
        guard let index = activeWordIndex, words.indices.contains(index) else { return nil }
        return words[index]
    }

    var wordNumber: Int { (activeWordIndex ?? 0) + 1 }

    var formattedRemaining: String {
        String(format: "%.1f", max(0, remaining))
    }

    var backendUnavailableMessage: String? {
        guard !service.isAvailable else { return nil }
        return FirebaseBootstrapper.unavailableReason?.explanation
            ?? "Playing with friends needs a game service."
    }

    var allPresentDrawingsDone: Bool {
        guard !players.isEmpty else { return false }
        return players.allSatisfy { snapshot.drawingDone.contains($0.id) }
    }

    var waitingForDrawingNames: [String] {
        players.filter { !snapshot.drawingDone.contains($0.id) }.map(\.name)
    }

    var canStartDrawing: Bool {
        isHost && phase == .lobby && playerCount >= 1
    }

    var canStartGuessing: Bool {
        isHost && phase == .drawing && playerCount >= 1 && allPresentDrawingsDone
    }

    var isMyDrawingDone: Bool {
        guard let me = myShortID else { return false }
        return snapshot.drawingDone.contains(me)
    }

    var isAllGuessingDone: Bool {
        guard let plan, !plan.players.isEmpty else { return false }
        return plan.players.allSatisfy { snapshot.guessingDone.contains($0) }
    }

    var isMyGuessingDone: Bool {
        guard let me = myShortID else { return false }
        return snapshot.guessingDone.contains(me)
    }

    var hasFinishedGuessing: Bool {
        guard let plan, let me = myShortID, let order = plan.orders[me] else { return false }
        let completed = completedWords
        return isMyGuessingDone || order.allSatisfy { completed.contains($0) }
    }

    var isGuessingPlayer: Bool {
        guard let plan, let me = myShortID else { return false }
        return plan.players.contains(me)
    }

    var guessProgress: Int {
        guard let plan, let me = myShortID else { return 0 }
        let completed = completedWords
        return (plan.orders[me] ?? []).filter { completed.contains($0) }.count
    }

    var myStanding: DoodleStanding? {
        guard let me = myShortID else { return nil }
        return results.first { $0.playerID == me }
    }

    var shareText: String {
        GameInvite.text(game: .doodle, code: sharedGameID ?? "")
    }

    // MARK: - Name

    func submitName(_ name: String) {
        guard let cleaned = PlayerIdentity.clean(name) else { return }
        playerName = cleaned
        PlayerIdentity.name = cleaned
        hasName = true
    }

    // MARK: - Room

    func createSharedGame() async {
        guard service.isAvailable, hasName else { return }

        let gameID = GameCode.make()
        let seed = DoodleWords.seed(avoiding: DoodleWordHistory().words)

        do {
            try await service.createGame(gameID: gameID,
                                         seed: seed,
                                         creatorName: playerName,
                                         playerID: PlayerIdentity.id)
            session = .shared(gameID: gameID, isHost: true)
            prepareSession()
            currentSeed = seed
            words = DoodleWords.draw(seed: seed)
            beginObserving(gameID: gameID)
        } catch {
            FirebaseBootstrapper.record(error, during: "Could not create a Vibe Doodle game")
            errorMessage = "Could not create the game: \(error.localizedDescription)"
        }
    }

    func joinSharedGame(code: String) async {
        guard service.isAvailable, hasName else { return }

        let gameID = GameCode.normalise(code)
        guard !gameID.isEmpty else { return }

        do {
            try await service.joinGame(gameID: gameID,
                                       playerID: PlayerIdentity.id,
                                       name: playerName)
            session = .shared(gameID: gameID, isHost: false)
            prepareSession()
            beginObserving(gameID: gameID)
        } catch {
            FirebaseBootstrapper.record(error, during: "Could not join a Vibe Doodle game")
            errorMessage = "Could not join that game: \(error.localizedDescription)"
        }
    }

    func setDrawSeconds(_ seconds: Int) async {
        guard isHost, phase == .lobby, DoodleRules.allowedDrawSeconds.contains(seconds),
              !isSettingDrawTime, let gameID = sharedGameID else { return }

        isSettingDrawTime = true
        do {
            try await service.setDrawSeconds(gameID: gameID, seconds: seconds)
        } catch {
            FirebaseBootstrapper.record(error, during: "Could not change the Vibe Doodle draw time")
            errorMessage = "Could not change the draw time: \(error.localizedDescription)"
        }
        isSettingDrawTime = false
    }

    func startDrawing() async {
        guard canStartDrawing, let gameID = sharedGameID else { return }
        do {
            try await service.startDrawing(gameID: gameID)
        } catch {
            FirebaseBootstrapper.record(error, during: "Could not start Vibe Doodle drawing")
            errorMessage = "Could not start the game: \(error.localizedDescription)"
        }
    }

    func startGuessing() async {
        guard canStartGuessing, let gameID = sharedGameID else { return }
        let guessers = players.map(\.id).filter { snapshot.drawingDone.contains($0) }.sorted()
        guard !guessers.isEmpty else { return }

        do {
            try await service.startGuessing(gameID: gameID, guessers: guessers)
        } catch {
            FirebaseBootstrapper.record(error, during: "Could not start Vibe Doodle guessing")
            errorMessage = "Could not start guessing: \(error.localizedDescription)"
        }
    }

    /// Fetches every drawing once the round is over and pairs it with the
    /// person it was dealt to and the guess they made.
    func loadGallery() async {
        guard !isLoadingGallery, galleryItems.isEmpty,
              resultsReady, let plan, let gameID = sharedGameID else { return }

        isLoadingGallery = true
        galleryError = nil
        do {
            let drawings = try await service.fetchAllDrawings(gameID: gameID)
            var items: [DoodleGalleryItem] = []
            let namedPlayers = plan.players.sorted {
                (snapshot.name(of: $0) ?? $0).localizedCaseInsensitiveCompare(snapshot.name(of: $1) ?? $1) == .orderedAscending
            }

            for word in plan.order {
                for guesser in namedPlayers {
                    let record = snapshot.guesses[guesser]?[word]
                    guard let artist = (record?.artist.isEmpty == false ? record?.artist : nil)
                            ?? plan.artists[word]?[guesser] else { continue }
                    let guess = record?.text ?? ""
                    let correct = !guess.isEmpty && DoodleWords.matches(guess, words[word])
                    let drawing = drawings[artist]?[word]
                    items.append(DoodleGalleryItem(
                        id: "\(artist)-\(word)",
                        wordIndex: word,
                        word: words[word],
                        artistID: artist,
                        artistName: snapshot.name(of: artist) ?? artist,
                        guesserID: guesser,
                        guesserName: snapshot.name(of: guesser) ?? guesser,
                        guess: guess,
                        correct: correct,
                        image: drawing.flatMap { DoodleImage.thumbnail($0) }
                    ))
                }
            }
            galleryItems = items
        } catch {
            galleryError = error.localizedDescription
        }
        isLoadingGallery = false
    }

    /// The host starts another round with the same room and the same people.
    func playAgain() async {
        guard isHost, phase == .guessing, resultsReady,
              !isRestarting, let gameID = sharedGameID else { return }

        var seed = DoodleWords.seed(avoiding: DoodleWordHistory().words)
        if seed == currentSeed { seed &+= 1 }

        isRestarting = true
        do {
            try await service.playAgain(gameID: gameID, seed: seed)
            isRestarting = false
        } catch {
            isRestarting = false
            FirebaseBootstrapper.record(error, during: "Could not restart Vibe Doodle")
            errorMessage = "Could not start another round: \(error.localizedDescription)"
        }
    }

    func leaveGame() {
        dropPresence()
        tearDownRoom()
        session = .lobby
        snapshot = DoodleSnapshot()
        words = []
        plan = nil
        currentSeed = nil
        errorMessage = nil
        canvas.clear()
        canvas.isEnabled = false
    }

    /// Called when the screen goes away. Presence comes off the roster, so a
    /// back tap does not leave a ghost waiting for drawings.
    func endSession() {
        dropPresence()
        tearDownRoom()
    }

    private func dropPresence() {
        guard let gameID = sharedGameID else { return }
        service.removePresence(gameID: gameID, playerID: PlayerIdentity.id)
    }

    private func tearDownRoom() {
        drawingTask?.cancel(); drawingTask = nil
        finishTask?.cancel(); finishTask = nil
        for task in uploadTasks.values { task.cancel() }
        uploadTasks = [:]
        service.stopObserving(observation)
        observation = nil
        service.removeServerOffset(offsetHandle)
        offsetHandle = nil
        SoundEngine.shared.deactivate()
        canvas.isEnabled = false
        canvas.clear()
    }

    private func prepareSession() {
        snapshot = DoodleSnapshot()
        errorMessage = nil
        resetRound()
    }

    /// Puts this device back to the start of a round, keeping the room and the
    /// roster. Used when the host starts another game with the same group.
    private func resetRound() {
        plan = nil
        results = []
        resultsReady = false
        galleryItems = []
        galleryError = nil
        isLoadingGallery = false
        errorMessage = nil
        isRestarting = false
        isSettingDrawTime = false
        didLogStart = false
        didLogFinish = false
        didMarkGuessingDone = false
        localCompleted = []
        savedCount = 0
        currentGuess = nil
        currentImage = nil
        currentDrawingIsBlank = false
        isLoadingDrawing = false
        isSubmittingGuess = false
        guessResult = nil
        guessText = ""
        resetDrawing()
    }

    private func beginObserving(gameID: String) {
        service.stopObserving(observation)
        observation = service.observe(gameID: gameID,
                                      playerID: PlayerIdentity.id,
                                      name: playerName) { [weak self] snapshot in
            self?.apply(snapshot)
        }
        offsetHandle = service.observeServerOffset { [weak self] offset in
            self?.serverOffset = offset
        }
    }

    // MARK: - Applying the room

    private func apply(_ newSnapshot: DoodleSnapshot) {
        let previous = snapshot
        snapshot = newSnapshot

        if let seed = newSnapshot.seed, seed != currentSeed {
            currentSeed = seed
            words = DoodleWords.draw(seed: seed)
            resetRound()
        }

        switch newSnapshot.phase {
        case .lobby:
            stopDrawingClock()
            plan = nil
            results = []
            resultsReady = false

        case .drawing:
            plan = nil
            results = []
            resultsReady = false

            if newSnapshot.drawStartedAt != drawingStartedAt {
                if newSnapshot.drawStartedAt != nil, !words.isEmpty {
                    // Remember the round on every device, not just the host's:
                    // if this player hosts next time their history should know
                    // what they have just drawn.
                    DoodleWordHistory().remember(words)
                }
                resetDrawing()
                drawingStartedAt = newSnapshot.drawStartedAt
            }
            if newSnapshot.drawStartedAt != nil {
                startDrawingClock()
            }

            if previous.phase != .drawing, !didLogStart {
                didLogStart = true
                AppAnalytics.gameStart(.doodle, mode: .shared)
                SoundEngine.shared.warmUp()
                Haptics.shared.prepare()
            }

        case .guessing:
            stopDrawingClock()
            if previous.phase != .guessing {
                SoundEngine.shared.deactivate()
                canvas.isEnabled = false
            }
            if plan == nil, let seed = newSnapshot.seed {
                let roundPlayers = newSnapshot.guessers.isEmpty
                    ? newSnapshot.players.keys.sorted()
                    : newSnapshot.guessers
                plan = DoodlePlan.make(seed: seed, players: roundPlayers, words: words)
            }
            updateResultsIfDone()
            syncGuess()
        }
    }

    // MARK: - Drawing phase

    private func startDrawingClock() {
        guard drawingTask == nil, phase == .drawing, !drawingFinished else { return }
        drawingClockOffset = serverOffset
        drawingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tickDrawing()
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }

    private func stopDrawingClock() {
        drawingTask?.cancel()
        drawingTask = nil
        isDrawingWindow = false
        canvas.isEnabled = false
    }

    private func resetDrawing() {
        stopDrawingClock()
        for task in uploadTasks.values { task.cancel() }
        uploadTasks = [:]
        activeWordIndex = nil
        drawingStartedAt = nil
        captureHoldWord = nil
        localElapsedOffset = 0
        isWaitingForStroke = false
        remaining = 0
        breakRemaining = 0
        savedCount = 0
        finishedWords = []
        savedWords = []
        capturedDrawings = [:]
        isFinishingDrawing = false
        drawingPhaseComplete = false
        isMarkingDrawingDone = false
        drawingFinished = false
        finishTask?.cancel()
        finishTask = nil
        lastBeepSecond = 4
        canvas.clear()
    }

    private func tickDrawing() {
        guard let start = snapshot.drawStartedAt, phase == .drawing else { return }
        let serverElapsed = Date().addingTimeInterval(drawingClockOffset).timeIntervalSince(start)
        var elapsed = max(0, serverElapsed - localElapsedOffset)

        // If the clock reaches the end of a word while a stroke is still under
        // the finger, hold the round there until the stroke ends. PencilKit
        // does not put an in-progress stroke into `drawing`; capturing at the
        // boundary would lose it.
        if let active = activeWordIndex, !finishedWords.contains(active), canvas.isUsingTool {
            let endOfWindow = Double(active) * DoodleRules.cycleSeconds(drawSeconds) + Double(drawSeconds)
            if elapsed >= endOfWindow {
                captureHoldWord = active
                isDrawingWindow = false
                isWaitingForStroke = true
                return
            }
        }

        if let held = captureHoldWord {
            // The finger has lifted. Keep the round at the end of that word,
            // capture it, and give the player their one-second pause from here.
            let endOfWindow = Double(held) * DoodleRules.cycleSeconds(drawSeconds) + Double(drawSeconds)
            localElapsedOffset += max(0, elapsed - endOfWindow)
            elapsed = endOfWindow
            endWord(held)
            captureHoldWord = nil
            isWaitingForStroke = false
            return
        }

        switch DoodleRules.moment(at: elapsed, drawSeconds: drawSeconds) {
        case .before:
            break

        case .drawing(let word, let remaining):
            // If a frame was missed and the clock jumped straight to the next
            // word, secure the old canvas before clearing it.
            if let previous = activeWordIndex, previous != word,
               !finishedWords.contains(previous) {
                endWord(previous)
            }
            if activeWordIndex != word {
                beginWord(word)
            } else if !canvas.isEnabled, !finishedWords.contains(word) {
                // The clock can sit on the same word across the STOP boundary.
                // Never leave the DRAW cue showing over a locked canvas.
                canvas.isEnabled = true
            }
            isDrawingWindow = true
            breakRemaining = 0
            self.remaining = remaining
            beepIfNeeded(remaining: remaining)

        case .pause(let word, let nextIn):
            isDrawingWindow = false
            remaining = 0
            breakRemaining = max(1, Int(ceil(nextIn)))

            guard activeWordIndex == word, !finishedWords.contains(word) else { break }

            // The last stroke may still be under the finger when the clock
            // reaches zero. Disabling the canvas at that instant discards it.
            // Give the tool a short grace to end, and capture as soon as it
            // does (or at a hard deadline before the next word).
            let sinceDrawEnded = DoodleRules.pauseSeconds - nextIn
            if sinceDrawEnded >= 0.18 {
                endWord(word)
            }

        case .finished:
            if let word = activeWordIndex, !finishedWords.contains(word) {
                endWord(word)
            }
            isDrawingWindow = false
            finishDrawingPhase()
            stopDrawingClock()
        }
    }

    private func beginWord(_ word: Int) {
        activeWordIndex = word
        isDrawingWindow = true
        isWaitingForStroke = false
        breakRemaining = 0
        lastBeepSecond = 4
        canvas.clear()
        canvas.isEnabled = true
        Haptics.shared.tap()
    }

    private func endWord(_ word: Int) {
        isDrawingWindow = false
        guard !finishedWords.contains(word) else { return }

        // Read the canvas *before* locking it. Disabling PencilKit first can
        // finish or discard the stroke that is still under the finger; the
        // small pause grace and the tool state make sure it has normally ended,
        // but the read is the last chance to keep every stroke.
        let drawing = canvas.capture()
        canvas.isEnabled = false
        isWaitingForStroke = false
        finishedWords.insert(word)
        capturedDrawings[word] = drawing
        upload(word: word, drawing: drawing)
    }

    private func beepIfNeeded(remaining: TimeInterval) {
        let second = Int(ceil(remaining))
        guard second >= 1, second <= 3, second != lastBeepSecond else { return }
        lastBeepSecond = second
        SoundEngine.shared.play(.tick, volume: 0.75)
        Haptics.shared.tap()
    }

    private func upload(word: Int, drawing: DoodleDrawing) {
        guard let gameID = sharedGameID else { return }
        let playerID = PlayerIdentity.id
        let service = service

        uploadTasks[word]?.cancel()
        uploadTasks[word] = Task { [weak self] in
            for attempt in 0..<8 {
                if Task.isCancelled { return }
                do {
                    try await service.uploadDrawing(gameID: gameID,
                                                    playerID: playerID,
                                                    wordIndex: word,
                                                    drawing: drawing)
                    guard !Task.isCancelled else { return }
                    self?.savedWords.insert(word)
                    self?.savedCount = self?.savedWords.count ?? 0
                    return
                } catch {
                    if attempt == 7 {
                        self?.errorMessage = "A drawing could not be saved. Check the connection and try again."
                        return
                    }
                    try? await Task.sleep(nanoseconds: 750_000_000)
                }
            }
        }
    }

    private func finishDrawingPhase() {
        guard !drawingFinished, !isFinishingDrawing else { return }
        drawingFinished = true
        drawingPhaseComplete = true
        isFinishingDrawing = true
        finishTask?.cancel()
        finishTask = Task { [weak self] in
            guard let self, let gameID = self.sharedGameID else {
                self?.isFinishingDrawing = false
                return
            }
            for task in self.uploadTasks.values {
                await task.value
            }

            // The clock can finish while the last upload is still going; give
            // anything that failed another chance before telling the room this
            // player is done.
            for word in 0..<DoodleRules.wordCount where !self.savedWords.contains(word) {
                guard let drawing = self.capturedDrawings[word] else { continue }
                self.upload(word: word, drawing: drawing)
                if let task = self.uploadTasks[word] { await task.value }
            }
            for word in 0..<DoodleRules.wordCount where !self.savedWords.contains(word) {
                guard let drawing = self.capturedDrawings[word] else { continue }
                do {
                    try await self.service.uploadDrawing(gameID: gameID,
                                                         playerID: PlayerIdentity.id,
                                                         wordIndex: word,
                                                         drawing: drawing)
                    self.savedWords.insert(word)
                } catch {
                    self.errorMessage = "Some drawings could not be saved. Check the connection and try again."
                }
            }
            self.savedCount = self.savedWords.count

            if self.savedWords.count < DoodleRules.wordCount {
                self.errorMessage = "Some drawings were missed. Keep the app open while the words are drawn."
            }

            guard self.savedWords.count == DoodleRules.wordCount,
                  !self.isMarkingDrawingDone else {
                self.isFinishingDrawing = false
                return
            }

            self.isMarkingDrawingDone = true
            do {
                try await self.service.markDrawingDone(gameID: gameID, playerID: PlayerIdentity.id)
            } catch {
                self.isMarkingDrawingDone = false
                self.errorMessage = "Could not mark your drawings complete: \(error.localizedDescription)"
            }
            self.isFinishingDrawing = false
        }
    }

    // MARK: - Guessing phase

    private var completedWords: Set<Int> {
        guard let me = myShortID else { return localCompleted }
        return localCompleted.union(Set(snapshot.guesses[me]?.keys ?? [:].keys))
    }

    private func syncGuess() {
        guard phase == .guessing, let plan, let me = myShortID, let order = plan.orders[me] else {
            return
        }
        // The write can update the guesses observer before `submitGuess` has
        // finished recording its result. Without this guard the next picture
        // would load behind the result card, which is exactly the early switch
        // this is here to prevent.
        guard !isSubmittingGuess, guessResult == nil, !isMyGuessingDone else { return }

        let completed = completedWords
        guard let word = order.first(where: { !completed.contains($0) }) else {
            markGuessingDone()
            return
        }

        if currentGuess?.wordIndex == word { return }
        guard let artist = plan.artists[word]?[me] else { return }

        currentGuess = DoodleCurrentGuess(wordIndex: word, artist: artist)
        currentImage = nil
        currentDrawingIsBlank = false
        isLoadingDrawing = true
        guessText = ""
        loadDrawing(word: word, artist: artist)
    }

    private func loadDrawing(word: Int, artist: String) {
        guard let gameID = sharedGameID else { return }
        let token = UUID()
        loadToken = token

        Task { [weak self] in
            guard let self else { return }
            do {
                let drawing = try await self.service.fetchDrawing(gameID: gameID,
                                                                  artist: artist,
                                                                  wordIndex: word)
                guard token == self.loadToken else { return }
                self.currentImage = DoodleImage.render(drawing)
                self.currentDrawingIsBlank = DoodleImage.isBlank(drawing)
                if self.currentImage == nil {
                    self.errorMessage = "That drawing could not be displayed."
                }
                self.isLoadingDrawing = false
            } catch {
                guard token == self.loadToken else { return }
                self.isLoadingDrawing = false
                self.errorMessage = "That drawing could not be loaded: \(error.localizedDescription)"
            }
        }
    }

    func retryDrawing() {
        guard let current = currentGuess else { return }
        isLoadingDrawing = true
        currentImage = nil
        currentDrawingIsBlank = false
        errorMessage = nil
        loadDrawing(word: current.wordIndex, artist: current.artist)
    }

    func submitGuess() {
        guard let current = currentGuess,
              !isSubmittingGuess, guessResult == nil else { return }
        let text = guessText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let gameID = sharedGameID else { return }

        let word = words[current.wordIndex]
        let correct = DoodleWords.matches(text, word)
        let artistName = snapshot.name(of: current.artist) ?? current.artist
        let artistIsMe = current.artist == myShortID

        isSubmittingGuess = true
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.service.submitGuess(gameID: gameID,
                                                   playerID: PlayerIdentity.id,
                                                   wordIndex: current.wordIndex,
                                                   text: text,
                                                   artist: current.artist)
                self.localCompleted.insert(current.wordIndex)
                // Clear the writing flag before the result becomes visible: the
                // Next button appears with that result, and a Next tapped while
                // the flag was still set would clear the screen without loading
                // the next picture.
                self.isSubmittingGuess = false
                self.guessResult = DoodleGuessResult(
                    correct: correct,
                    word: word,
                    artistName: artistName,
                    artistIsMe: artistIsMe,
                    guesserPoint: correct ? 1 : 0,
                    artistPoint: correct && !artistIsMe ? 2 : 0
                )
                self.guessText = text
            } catch {
                self.isSubmittingGuess = false
                self.errorMessage = "Your guess could not be sent: \(error.localizedDescription)"
            }
        }
    }

    func nextGuess() {
        guard guessResult != nil else { return }
        guessResult = nil
        guessText = ""
        currentGuess = nil
        currentImage = nil
        currentDrawingIsBlank = false
        syncGuess()
    }

    private func markGuessingDone() {
        guard !didMarkGuessingDone, !isMyGuessingDone, let gameID = sharedGameID else { return }
        didMarkGuessingDone = true
        Task { [weak self] in
            do {
                try await self?.service.markGuessingDone(gameID: gameID, playerID: PlayerIdentity.id)
            } catch {
                self?.didMarkGuessingDone = false
                self?.errorMessage = "Could not finish guessing: \(error.localizedDescription)"
            }
        }
    }

    private func updateResultsIfDone() {
        guard let plan, isAllGuessingDone else {
            results = []
            resultsReady = false
            return
        }

        results = DoodleScoring.standings(plan: plan,
                                          guesses: snapshot.guesses,
                                          names: snapshot.players.mapValues(\.name),
                                          me: myShortID)
        guard !resultsReady else { return }
        resultsReady = true
        guard !didLogFinish else { return }
        didLogFinish = true
        AppAnalytics.gameFinish(.doodle,
                                mode: .shared,
                                outcome: .completed,
                                score: myStanding?.total ?? 0,
                                seconds: Int(DoodleRules.totalSeconds(drawSeconds)))
    }
}
