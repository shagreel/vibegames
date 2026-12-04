import Foundation
import FirebaseDatabase

/// A shared Vibe Doodle room as one device sees it.
///
///     doodle/{gameId}
///       meta/                 seed, creator, host, createdAt, phase,
///                             drawStartedAt, guessStartedAt, guessers
///       players/{shortID}     { name, joinedAt }   — who is here now
///       names/{shortID}       the name, for good   — who was here at all
///       drawings/{shortID}/{wordIndex}   { data, width, height, updatedAt }
///       guesses/{shortID}/{wordIndex}    { text, artist, createdAt }
///       done/drawing/{shortID}           true
///       done/guessing/{shortID}          true
///
/// The drawings are PNG, base64 encoded because there is no Storage bucket in
/// this project. (Old rooms hold PencilKit data; the format is detected from the
/// bytes.) The board, the word order and who sees whose drawing are all derived
/// from the seed, so only the pictures are sent.
struct DoodleSnapshot: Equatable {
    var exists = false
    var seed: UInt32?
    var creator: String?
    var host: String?
    var phase: DoodlePhase = .lobby
    var drawSeconds: Int = DoodleRules.defaultDrawSeconds
    var drawStartedAt: Date?
    var guessStartedAt: Date?
    var guessers: [String] = []
    /// Everybody who was in the round when it started, from `meta/roster`.
    /// Names outlive presence, and so does the cast: a player who leaves is
    /// still one of the round's artists.
    var roster: [String] = []
    var players: [String: DoodlePlayer] = [:]
    /// Names that survive a player leaving, so a room does not start calling
    /// somebody by their short id in the results and the gallery. Presence
    /// (`players`) comes off the roster; this does not.
    var names: [String: String] = [:]
    var drawingDone: Set<String> = []
    var guessingDone: Set<String> = []
    var guesses: [String: [Int: DoodleGuess]] = [:]

    var playerCount: Int { players.count }

    func name(of playerID: String) -> String? {
        players[playerID]?.name ?? names[playerID]
    }

    init() {}

    init(meta: Any?, players: Any?, names: Any?, done: Any?, guesses: Any?) {
        if let object = meta as? [String: Any] {
            exists = true
            creator = object["creator"] as? String
            host = object["host"] as? String

            if let rawSeed = object["seed"] as? NSNumber {
                let value = rawSeed.uint64Value
                if value <= UInt64(UInt32.max) { seed = UInt32(value) }
            }
            phase = DoodlePhase(raw: object["phase"] as? String)
            if let rawDrawSeconds = (object["drawSeconds"] as? NSNumber)?.intValue {
                drawSeconds = DoodleRules.sanitisedDrawSeconds(rawDrawSeconds)
            }
            drawStartedAt = Self.date(from: object["drawStartedAt"])
            guessStartedAt = Self.date(from: object["guessStartedAt"])

            if let raw = object["guessers"] as? String, !raw.isEmpty {
                guessers = raw.split(separator: ",").map(String.init)
            }
            if let raw = object["roster"] as? String, !raw.isEmpty {
                roster = raw.split(separator: ",").map(String.init)
            }
        }

        if let roster = players as? [String: Any] {
            for (id, value) in roster {
                guard let entry = value as? [String: Any],
                      let name = entry["name"] as? String else { continue }
                self.players[id] = DoodlePlayer(id: id, name: name)
            }
        }

        if let names = names as? [String: Any] {
            for (player, value) in names {
                if let name = value as? String, !name.isEmpty {
                    self.names[player] = name
                }
            }
        }

        if let done = done as? [String: Any] {
            if let drawing = done["drawing"] as? [String: Any] {
                drawingDone = Set(drawing.compactMap { $0.value as? Bool == true ? $0.key : nil })
            }
            if let guessing = done["guessing"] as? [String: Any] {
                guessingDone = Set(guessing.compactMap { $0.value as? Bool == true ? $0.key : nil })
            }
        }

        if let raw = guesses as? [String: Any] {
            for (guesser, value) in raw {
                var byWord: [Int: DoodleGuess] = [:]
                // The word keys are 0...14. Once enough are present Firebase
                // returns that node as an array with NSNull holes, just as it
                // does for Vibe Pairings' takes. Casting only to a dictionary
                // silently emptied every guess and made the final score 0.
                for (word, entry) in Self.wordEntries(from: value) {
                    guard let object = entry as? [String: Any],
                          let text = object["text"] as? String,
                          let artist = object["artist"] as? String else { continue }
                    let createdAt = (object["createdAt"] as? NSNumber)?.intValue ?? 0
                    byWord[word] = DoodleGuess(text: text, artist: artist, createdAt: createdAt)
                }
                self.guesses[guesser] = byWord
            }
        }
    }

    /// A node keyed by word index, in either shape Firebase can return it.
    static func wordEntries(from value: Any?) -> [(Int, Any)] {
        if let entries = value as? [String: Any] {
            return entries.compactMap { key, entry in
                guard let word = Int(key) else { return nil }
                return (word, entry)
            }
        }
        if let entries = value as? [Any] {
            return entries.enumerated().compactMap { index, entry in
                entry is NSNull ? nil : (index, entry)
            }
        }
        return []
    }

    private static func date(from value: Any?) -> Date? {
        guard let number = value as? NSNumber else { return nil }
        let milliseconds = number.doubleValue
        guard milliseconds > 0 else { return nil }
        return Date(timeIntervalSince1970: milliseconds / 1000)
    }
}

/// The three observers a room needs.
///
/// The drawings are the one thing not observed: a round of fifteen PencilKit
/// documents is far too much to send to every phone. A guesser fetches just the
/// one picture in front of them.
final class DoodleObservation {
    fileprivate var handles: [(query: DatabaseQuery, handle: DatabaseHandle)] = []
    fileprivate var meta: Any?
    fileprivate var players: Any?
    fileprivate var names: Any?
    fileprivate var done: Any?
    fileprivate var guesses: Any?
    fileprivate var onChange: ((DoodleSnapshot) -> Void)?

    fileprivate func emit() {
        onChange?(DoodleSnapshot(meta: meta,
                                 players: players,
                                 names: names,
                                 done: done,
                                 guesses: guesses))
    }
}

enum DoodleFailure: LocalizedError {
    case unavailable(String)
    case alreadyStarted
    case missingRoom
    case badDrawing

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason):
            return reason
        case .alreadyStarted:
            return "That game has already started. Ask the host for a new code."
        case .missingRoom:
            return "That room could not be found."
        case .badDrawing:
            return "A drawing was missing or unreadable."
        }
    }
}

@MainActor
final class DoodleService {

    static let shared = DoodleService()
    private init() {}

    var isAvailable: Bool { FirebaseBootstrapper.database != nil }

    private var database: Database? { FirebaseBootstrapper.database }

    private func gameReference(_ gameID: String) -> DatabaseReference? {
        database?.reference(withPath: "doodle/\(gameID)")
    }

    static func shortID(playerID: String, gameID: String) -> String {
        ShortID.of(playerID: playerID, gameID: gameID)
    }

    // MARK: - Observing

    func observe(gameID: String,
                 playerID: String?,
                 name: String?,
                 onChange: @escaping (DoodleSnapshot) -> Void,
                 onReconnect: (() -> Void)? = nil) -> DoodleObservation? {
        guard let reference = gameReference(gameID) else { return nil }

        let observation = DoodleObservation()
        observation.onChange = onChange

        let meta = reference.child("meta")
        observation.handles.append((meta, meta.observe(.value) { [weak observation] snapshot in
            observation?.meta = snapshot.value
            observation?.emit()
        }))

        let players = reference.child("players")
        observation.handles.append((players, players.observe(.value) { [weak observation] snapshot in
            observation?.players = snapshot.value
            observation?.emit()
        }))

        let names = reference.child("names")
        observation.handles.append((names, names.observe(.value) { [weak observation] snapshot in
            observation?.names = snapshot.value
            observation?.emit()
        }))

        let done = reference.child("done")
        observation.handles.append((done, done.observe(.value) { [weak observation] snapshot in
            observation?.done = snapshot.value
            observation?.emit()
        }))

        let guesses = reference.child("guesses")
        observation.handles.append((guesses, guesses.observe(.value) { [weak observation] snapshot in
            observation?.guesses = snapshot.value
            observation?.emit()
        }))

        if let playerID, let database {
            let connected = database.reference(withPath: ".info/connected")
            observation.handles.append((connected, connected.observe(.value) { [weak self] snapshot in
                guard snapshot.value as? Bool == true else { return }
                Task { try? await self?.markPresent(gameID: gameID, playerID: playerID, name: name) }
                // A connection that has just come back is the moment to send
                // whatever the room is still missing.
                onReconnect?()
            }))
        }

        return observation
    }

    func stopObserving(_ observation: DoodleObservation?) {
        guard let observation else { return }
        for (query, handle) in observation.handles {
            query.removeObserver(withHandle: handle)
        }
        observation.handles = []
        observation.onChange = nil
    }

    /// The server clock, in seconds relative to this phone's clock.
    ///
    /// Every drawing word starts and stops at the same moment for everybody, so
    /// the drawing windows are measured against the database's clock rather than
    /// the phone's. A wrong phone clock would otherwise start a word late.
    func observeServerOffset(_ onChange: @escaping (TimeInterval) -> Void) -> DatabaseHandle? {
        guard let database else { return nil }
        let offset = database.reference(withPath: ".info/serverTimeOffset")
        return offset.observe(.value) { snapshot in
            let milliseconds = (snapshot.value as? NSNumber)?.doubleValue ?? 0
            onChange(milliseconds / 1000)
        }
    }

    func removeServerOffset(_ handle: DatabaseHandle?) {
        guard let handle, let database else { return }
        database.reference(withPath: ".info/serverTimeOffset").removeObserver(withHandle: handle)
    }

    // MARK: - Room setup

    func createGame(gameID: String,
                    seed: UInt32,
                    creatorName: String,
                    playerID: String) async throws {
        guard let reference = gameReference(gameID) else {
            throw DoodleFailure.unavailable("The game service is not available.")
        }

        let short = Self.shortID(playerID: playerID, gameID: gameID)
        try await reference.child("meta").setValue([
            "seed": Int(seed),
            "creator": creatorName,
            "host": short,
            "createdAt": Self.milliseconds(Date()),
            "phase": DoodlePhase.lobby.rawValue,
            "drawSeconds": DoodleRules.defaultDrawSeconds,
        ])
        try await markPresent(gameID: gameID, playerID: playerID, name: creatorName)
    }

    func joinGame(gameID: String, playerID: String, name: String) async throws {
        guard let reference = gameReference(gameID) else {
            throw DoodleFailure.unavailable("The game service is not available.")
        }

        let meta = try await reference.child("meta").getData()
        guard meta.exists() else { throw DoodleFailure.missingRoom }
        let phase = DoodlePhase(raw: (meta.value as? [String: Any])?["phase"] as? String)
        if phase != .lobby {
            // A reconnect is not a new player. Their name in the room's memory
            // is the proof that they were part of this round: coming back to a
            // round already under way is the whole point of remembering it.
            guard try await wasInRound(gameID: gameID, playerID: playerID) else {
                throw DoodleFailure.alreadyStarted
            }
        }

        try await markPresent(gameID: gameID, playerID: playerID, name: name)
    }

    /// Whether this player was part of the round already.
    ///
    /// The room remembers a name for everybody who joined, and a name is not
    /// removed when they leave, so it is the cheapest reliable answer. Progress
    /// covers a client that joined before names were written.
    private func wasInRound(gameID: String, playerID: String) async throws -> Bool {
        guard let reference = gameReference(gameID) else { return false }
        let short = Self.shortID(playerID: playerID, gameID: gameID)
        for path in ["names/\(short)", "done/drawing/\(short)",
                     "guesses/\(short)", "drawings/\(short)"] {
            if let entry = try? await reference.child(path).getData(), entry.exists() {
                return true
            }
        }
        return false
    }

    private func markPresent(gameID: String, playerID: String, name: String? = nil) async throws {
        guard let reference = gameReference(gameID)?.child("players")
            .child(Self.shortID(playerID: playerID, gameID: gameID)) else { return }

        if let name {
            try await reference.setValue([
                "name": name,
                "joinedAt": Self.milliseconds(Date()),
            ])
            // The room remembers the name after the person goes. Presence is
            // what leaves; a results table that says "a1b2c3d4" instead of
            // "Sam" is the note this node answers.
            try await gameReference(gameID)?.child("names")
                .child(Self.shortID(playerID: playerID, gameID: gameID))
                .setValue(name)
        } else if let current = try? await reference.getData(),
                  let entry = current.value as? [String: Any],
                  entry["name"] is String {
            try await reference.updateChildValues([
                "joinedAt": Self.milliseconds(Date()),
            ])
        } else {
            // A rejoin with no name cannot happen through the UI, but leaving
            // the presence entry alone is better than writing a nameless one.
            return
        }
        try await reference.onDisconnectRemoveValue()
    }

    /// Writes a name the room is missing.
    ///
    /// Anybody in the room can do this from what `players` already says, which
    /// is what heals a room whose players joined before their client wrote
    /// `names` — or a tab that has been open since before that existed. Without
    /// it, a room only started remembering names at the moment everybody
    /// happened to reconnect.
    func rememberName(gameID: String, shortID: String, name: String) async throws {
        guard let reference = gameReference(gameID)?.child("names").child(shortID) else { return }
        try await reference.setValue(name)
    }

    /// The words this player has already put in the room.
    func drawnWords(gameID: String, playerID: String) async throws -> Set<Int> {
        guard let reference = gameReference(gameID)?.child("drawings")
            .child(Self.shortID(playerID: playerID, gameID: gameID)) else { return [] }
        let snapshot = try await reference.getData()
        guard let object = snapshot.value as? [String: Any] else { return [] }
        return Set(object.keys.compactMap(Int.init))
    }

    /// The name the room remembers for a player, present or not.
    ///
    /// Presence comes off the roster when somebody leaves; this is the memory
    /// the results and the gallery read instead of falling back to a short id.
    func storedName(gameID: String, playerID: String) async throws -> String? {
        guard let reference = gameReference(gameID)?.child("names")
            .child(Self.shortID(playerID: playerID, gameID: gameID)) else { return nil }
        let snapshot = try await reference.getData()
        return snapshot.value as? String
    }

    func removePresence(gameID: String, playerID: String) {
        gameReference(gameID)?.child("players")
            .child(Self.shortID(playerID: playerID, gameID: gameID))
            .removeValue()
    }

    // MARK: - Phase changes

    func setDrawSeconds(gameID: String, seconds: Int) async throws {
        guard let reference = gameReference(gameID) else { return }
        guard DoodleRules.allowedDrawSeconds.contains(seconds) else { return }
        try await reference.child("meta/drawSeconds").setValue(seconds)
    }

    func startDrawing(gameID: String, roster: [String]) async throws {
        guard let reference = gameReference(gameID) else { return }
        try await reference.updateChildValues([
            "meta/phase": DoodlePhase.drawing.rawValue,
            "meta/drawStartedAt": ServerValue.timestamp(),
            // The cast, written down once: everybody here is part of the round
            // from now on, even if they close the app before it ends.
            "meta/roster": roster.sorted().joined(separator: ","),
        ])
    }

    func startGuessing(gameID: String, guessers: [String]) async throws {
        guard let reference = gameReference(gameID) else { return }
        try await reference.updateChildValues([
            "meta/phase": DoodlePhase.guessing.rawValue,
            "meta/guessStartedAt": ServerValue.timestamp(),
            "meta/guessers": guessers.sorted().joined(separator: ","),
        ])
    }

    /// Clears the finished round and puts the same room back in its lobby with a
    /// fresh set of words. One multi-path write, so nobody sees a half-cleared
    /// room while the players are still on the ranking.
    func playAgain(gameID: String, seed: UInt32) async throws {
        guard let reference = gameReference(gameID) else { return }
        try await reference.updateChildValues([
            "meta/seed": Int(seed),
            "meta/phase": DoodlePhase.lobby.rawValue,
            "meta/drawStartedAt": 0,
            "meta/guessStartedAt": 0,
            "meta/guessers": "",
            "drawings": NSNull(),
            "guesses": NSNull(),
            "done": NSNull(),
        ])
    }

    // MARK: - Drawing

    func uploadDrawing(gameID: String,
                       playerID: String,
                       wordIndex: Int,
                       drawing: DoodleDrawing) async throws {
        guard let reference = gameReference(gameID) else { return }
        let short = Self.shortID(playerID: playerID, gameID: gameID)
        // Fitted to the room's limit here rather than refused: a drawing that
        // is too large is a drawing the room never gets, and no retry fixes a
        // size.
        guard let png = DoodleImage.uploadPNG(from: drawing) else {
            throw DoodleFailure.badDrawing
        }
        let data = png.base64EncodedString()
        guard data.count <= 400_000 else {
            throw DoodleFailure.badDrawing
        }
        try await reference.child("drawings/\(short)/\(wordIndex)").setValue([
            "data": data,
            "width": drawing.width,
            "height": drawing.height,
            "updatedAt": Self.milliseconds(Date()),
        ])
    }

    /// Every drawing in the room, for the end-of-game gallery.
    ///
    /// This is the one read that wants the lot rather than one picture. The
    /// gallery is opened after a round, so a single fetch is cheaper than a
    /// hundred small ones.
    func fetchAllDrawings(gameID: String) async throws -> [String: [Int: DoodleDrawing]] {
        guard let reference = gameReference(gameID)?.child("drawings") else {
            throw DoodleFailure.missingRoom
        }
        let snapshot = try await reference.getData()
        guard let players = snapshot.value as? [String: Any] else { return [:] }

        var result: [String: [Int: DoodleDrawing]] = [:]
        for (artist, value) in players {
            var byWord: [Int: DoodleDrawing] = [:]
            for (word, entry) in DoodleSnapshot.wordEntries(from: value) {
                guard let object = entry as? [String: Any],
                      let drawing = Self.drawing(from: object) else { continue }
                byWord[word] = drawing
            }
            result[artist] = byWord
        }
        return result
    }

    func fetchDrawing(gameID: String, artist: String, wordIndex: Int) async throws -> DoodleDrawing {
        guard let reference = gameReference(gameID)?
            .child("drawings/\(artist)/\(wordIndex)") else {
            throw DoodleFailure.missingRoom
        }
        let snapshot = try await reference.getData()
        guard let object = snapshot.value as? [String: Any],
              let drawing = Self.drawing(from: object) else {
            throw DoodleFailure.badDrawing
        }
        return drawing
    }

    private static func drawing(from object: [String: Any]) -> DoodleDrawing? {
        guard let encoded = object["data"] as? String,
              let data = Data(base64Encoded: encoded) else { return nil }
        let width = (object["width"] as? NSNumber)?.doubleValue ?? 300
        let height = (object["height"] as? NSNumber)?.doubleValue ?? 300
        return DoodleDrawing(data: data, width: width, height: height,
                             format: DoodleDrawingFormat.detect(data))
    }

    func markDrawingDone(gameID: String, playerID: String) async throws {
        guard let reference = gameReference(gameID) else { return }
        let short = Self.shortID(playerID: playerID, gameID: gameID)
        try await reference.child("done/drawing/\(short)").setValue(true)
    }

    // MARK: - Guessing

    func submitGuess(gameID: String,
                     playerID: String,
                     wordIndex: Int,
                     text: String,
                     artist: String) async throws {
        guard let reference = gameReference(gameID) else { return }
        let short = Self.shortID(playerID: playerID, gameID: gameID)
        try await reference.child("guesses/\(short)/\(wordIndex)").setValue([
            "text": String(text.prefix(60)),
            "artist": artist,
            "createdAt": Self.milliseconds(Date()),
        ])
    }

    func markGuessingDone(gameID: String, playerID: String) async throws {
        guard let reference = gameReference(gameID) else { return }
        let short = Self.shortID(playerID: playerID, gameID: gameID)
        try await reference.child("done/guessing/\(short)").setValue(true)
    }

    private static func milliseconds(_ date: Date) -> Int {
        Int(date.timeIntervalSince1970 * 1000)
    }
}
