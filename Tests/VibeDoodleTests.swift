import PencilKit
import UIKit
import XCTest
@testable import VibeGames

/// The words, the clock and the matching rules.
final class DoodleWordsTests: XCTestCase {

    func testTheBankIsLargeEnoughAndHasNoRepeats() {
        XCTAssertGreaterThanOrEqual(DoodleWords.all.count, 300)
        XCTAssertEqual(Set(DoodleWords.all).count, DoodleWords.all.count)
        XCTAssertTrue(DoodleWords.all.allSatisfy { !$0.isEmpty && $0 == $0.lowercased() })
        XCTAssertTrue(DoodleWords.all.allSatisfy { $0.count <= 20 })
    }

    func testARoundDrawsTheSameFifteenWordsFromTheSameSeed() {
        let first = DoodleWords.draw(seed: 42)
        let second = DoodleWords.draw(seed: 42)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.count, DoodleRules.wordCount)
        XCTAssertEqual(Set(first).count, DoodleRules.wordCount)
        XCTAssertTrue(first.allSatisfy(DoodleWords.all.contains))
    }

    func testDifferentSeedsDealDifferentWords() {
        XCTAssertNotEqual(DoodleWords.draw(seed: 1), DoodleWords.draw(seed: 2))
    }

    func testANewSeedAvoidsTheWordsDrawnRecently() {
        let recent = DoodleWords.draw(seed: 1234)
            + DoodleWords.draw(seed: 5678)
            + DoodleWords.draw(seed: 9012)
        let seed = DoodleWords.seed(avoiding: recent)
        let next = DoodleWords.draw(seed: seed)
        XCTAssertTrue(Set(next).isDisjoint(with: recent),
                      "a new round should not repeat the last three rounds")
    }

    func testTheSeedAvoidsRecentWordsWithoutRepeatingTheOldSeed() {
        let recent = DoodleWords.draw(seed: 42)
        let seed = DoodleWords.seed(avoiding: recent)
        XCTAssertNotEqual(seed, 42)
        XCTAssertEqual(DoodleWords.draw(seed: seed), DoodleWords.draw(seed: seed),
                       "the chosen seed still deals a shared, stable order")
    }

    func testGuessesIgnoreCaseSpacingAndPunctuation() {
        XCTAssertTrue(DoodleWords.matches("Ice Cream", "ice cream"))
        XCTAssertTrue(DoodleWords.matches("ice-cream!", "ice cream"))
        XCTAssertTrue(DoodleWords.matches("ICECREAM", "ice cream"))
        XCTAssertFalse(DoodleWords.matches("ice", "ice cream"))
        XCTAssertFalse(DoodleWords.matches("", "dog"))
    }

    func testSynonymsAndSimpleMisspellingsAreAccepted() {
        XCTAssertTrue(DoodleWords.matches("bike", "bicycle"))
        XCTAssertTrue(DoodleWords.matches("airplane", "plane"))
        XCTAssertTrue(DoodleWords.matches("ship", "boat"))
        XCTAssertTrue(DoodleWords.matches("bycicle", "bicycle"))
        XCTAssertTrue(DoodleWords.matches("bicylce", "bicycle"))
        XCTAssertTrue(DoodleWords.matches("apples", "apple"))
        XCTAssertTrue(DoodleWords.matches("giraf", "giraffe"))
    }

    /// The note was "abbreviations should work as a valid guess": a dinosaur
    /// drawn is not lost to "dino", which is how the word is said.
    func testShortFormsOfLongWordsAreAccepted() {
        XCTAssertTrue(DoodleWords.matches("dino", "dinosaur"))
        XCTAssertTrue(DoodleWords.matches("melon", "watermelon"))
        XCTAssertTrue(DoodleWords.matches("heli", "helicopter"))
        XCTAssertTrue(DoodleWords.matches("broc", "broccoli"))
        XCTAssertTrue(DoodleWords.matches("skate", "skateboard"))
        XCTAssertTrue(DoodleWords.matches("lolly", "lollipop"))

        // Four letters is the floor: a stub that could be anything is not a
        // guess, it is a guess at a guess.
        XCTAssertFalse(DoodleWords.matches("din", "dinosaur"))
        XCTAssertFalse(DoodleWords.matches("bro", "broccoli"))
    }

    /// Close is not the same as a synonym: a category word and a different
    /// bank word must not score.
    func testCategoriesAndOtherBankWordsAreNotAccepted() {
        XCTAssertFalse(DoodleWords.matches("fruit", "apple"))
        XCTAssertFalse(DoodleWords.matches("house", "horse"))
        XCTAssertFalse(DoodleWords.matches("train", "rain"))
        XCTAssertFalse(DoodleWords.matches("car", "cat"))
        // "star" is a drawing of its own, so it cannot also be a starfish.
        XCTAssertFalse(DoodleWords.matches("star", "starfish"))
        XCTAssertFalse(DoodleWords.matches("?", "dog"))
    }
}

final class DoodleWordHistoryTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "DoodleWordHistoryTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testHistoryKeepsTheLastThreeRoundsNewestFirst() {
        let history = DoodleWordHistory(defaults: defaults)
        let rounds = (0..<4).map { round in
            (0..<DoodleRules.wordCount).map { "word-\(round)-\($0)" }
        }
        for round in rounds {
            history.remember(round)
        }

        XCTAssertEqual(history.words, Array(rounds[3] + rounds[2] + rounds[1]))
        XCTAssertEqual(history.words.count, DoodleWordHistory.limit)
        XCTAssertFalse(history.words.contains(rounds[0][0]))
    }

    func testRepeatedWordsAreStoredOnce() {
        let history = DoodleWordHistory(defaults: defaults)
        history.remember(["dog", "cat"])
        history.remember(["cat", "fish"])
        XCTAssertEqual(history.words, ["cat", "fish", "dog"])
    }

    func testResetClearsTheHistory() {
        let history = DoodleWordHistory(defaults: defaults)
        history.remember(["dog"])
        history.reset()
        XCTAssertTrue(history.words.isEmpty)
    }
}

@MainActor
final class DoodleDrawingTests: XCTestCase {

    func testAnEmptyCanvasIsRecognisedAsBlank() {
        let empty = DoodleDrawing(data: PKDrawing().dataRepresentation(),
                                  width: 300, height: 300)
        XCTAssertTrue(DoodleImage.isBlank(empty))
        XCTAssertTrue(DoodleImage.isBlank(DoodleDrawing(data: Data(), width: 300, height: 300)))
    }

    /// The note: "The iPad did not send all the images and the retry never sent
    /// it either." A picture over the room's limit is refused on every attempt,
    /// so the upload has to fit it — a dense drawing at the old 2x render can
    /// reach the limit on its own.
    func testAnOversizedDrawingIsShrunkToWhatTheRoomWillTake() throws {
        // Noise, because it is the least compressible picture there is: this is
        // the worst case, and it must still get through.
        let side = 1240
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let noisy = UIGraphicsImageRenderer(size: CGSize(width: side, height: side),
                                            format: format).image { context in
            var generator = SeededGenerator(seed: 12_345)
            for _ in 0..<24_000 {
                let x = CGFloat(UInt32.random(in: 0..<UInt32(side), using: &generator))
                let y = CGFloat(UInt32.random(in: 0..<UInt32(side), using: &generator))
                UIColor(red: .random(in: 0...1, using: &generator),
                        green: .random(in: 0...1, using: &generator),
                        blue: .random(in: 0...1, using: &generator),
                        alpha: 1).setFill()
                context.fill(CGRect(x: x, y: y, width: 6, height: 6))
            }
        }
        let png = try XCTUnwrap(noisy.pngData())
        XCTAssertGreaterThan(png.base64EncodedString().count, 380_000,
                             "the fixture should start out too large for the room")

        let drawing = DoodleDrawing(data: png, width: Double(side), height: Double(side),
                                    format: .png)
        let fitted = try XCTUnwrap(DoodleImage.uploadPNG(from: drawing))
        XCTAssertLessThanOrEqual(fitted.base64EncodedString().count, 380_000)
        XCTAssertNotNil(UIImage(data: fitted), "and it should still be a picture")
    }

    func testASmallDrawingIsSentAsItIs() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60),
                                            format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
            UIColor.black.setFill()
            context.fill(CGRect(x: 20, y: 20, width: 20, height: 20))
        }
        let png = try XCTUnwrap(small.pngData())
        let drawing = DoodleDrawing(data: png, width: 60, height: 60, format: .png)

        XCTAssertEqual(DoodleImage.uploadPNG(from: drawing), png,
                       "nothing to shrink, so nothing is re-encoded")
    }

    func testAPNGRoundTripIsRenderedAndBlankIsRecognised() {
        let white = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        }
        let blank = DoodleDrawing(data: white.pngData()!,
                                  width: 100, height: 100, format: .png)
        XCTAssertTrue(DoodleImage.isBlank(blank))
        XCTAssertNotNil(DoodleImage.render(blank))

        let line = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            UIColor.black.setStroke()
            context.cgContext.setLineWidth(5)
            context.cgContext.move(to: CGPoint(x: 20, y: 20))
            context.cgContext.addLine(to: CGPoint(x: 80, y: 80))
            context.cgContext.strokePath()
        }
        let drawn = DoodleDrawing(data: line.pngData()!,
                                  width: 100, height: 100, format: .png)
        XCTAssertFalse(DoodleImage.isBlank(drawn))
        XCTAssertNotNil(DoodleImage.render(drawn))
    }

    /// SwiftUI can detach and rebuild the PencilKit view between frames. The
    /// controller keeps the last change so the drawing made on the old view is
    /// still there — and still captured — after the new one is attached.
    func testADrawingSurvivesTheCanvasBeingRebuilt() {
        let controller = DoodleCanvasController()
        let first = PKCanvasView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        controller.attach(first)

        let point = PKStrokePoint(location: CGPoint(x: 20, y: 20),
                                  timeOffset: 0,
                                  size: CGSize(width: 5, height: 5),
                                  opacity: 1,
                                  force: 1,
                                  azimuth: 0,
                                  altitude: 0)
        let path = PKStrokePath(controlPoints: [point], creationDate: Date())
        let stroke = PKStroke(ink: PKInk(.pen, color: .black), path: path)
        let drawing = PKDrawing(strokes: [stroke])

        first.drawing = drawing
        controller.drawingDidChange(drawing)

        let second = PKCanvasView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        controller.attach(second)
        XCTAssertEqual(second.drawing.strokes.count, 1,
                       "a rebuilt canvas should get the drawing back")
        XCTAssertFalse(DoodleImage.isBlank(controller.capture()),
                       "and the capture should not read a fresh empty canvas")
    }
}

final class DoodleTimelineTests: XCTestCase {

    func testTheDefaultIsFourSecondsLiveAndOneSecondLocked() {
        XCTAssertEqual(DoodleRules.defaultDrawSeconds, 4)
        XCTAssertEqual(DoodleRules.totalSeconds(4), 75)
        XCTAssertEqual(DoodleRules.moment(at: 0), .drawing(word: 0, remaining: 4))
        XCTAssertEqual(DoodleRules.moment(at: 3.5), .drawing(word: 0, remaining: 0.5))
        XCTAssertEqual(DoodleRules.moment(at: 4), .pause(word: 0, nextIn: 1))
        XCTAssertEqual(DoodleRules.moment(at: 4.5), .pause(word: 0, nextIn: 0.5))
        XCTAssertEqual(DoodleRules.moment(at: 5), .drawing(word: 1, remaining: 4))
        XCTAssertEqual(DoodleRules.moment(at: 74.5), .pause(word: 14, nextIn: 0.5))
        XCTAssertEqual(DoodleRules.moment(at: 75), .finished)
        XCTAssertEqual(DoodleRules.moment(at: 900), .finished)
    }

    func testThreeAndFiveSecondWindows() {
        XCTAssertEqual(DoodleRules.moment(at: 0, drawSeconds: 3),
                       .drawing(word: 0, remaining: 3))
        XCTAssertEqual(DoodleRules.moment(at: 3, drawSeconds: 3),
                       .pause(word: 0, nextIn: 1))
        XCTAssertEqual(DoodleRules.moment(at: 4, drawSeconds: 3),
                       .drawing(word: 1, remaining: 3))
        XCTAssertEqual(DoodleRules.totalSeconds(3), 60)

        XCTAssertEqual(DoodleRules.moment(at: 5, drawSeconds: 5),
                       .pause(word: 0, nextIn: 1))
        XCTAssertEqual(DoodleRules.moment(at: 6, drawSeconds: 5),
                       .drawing(word: 1, remaining: 5))
        XCTAssertEqual(DoodleRules.totalSeconds(5), 90)
    }

    func testAnUnknownDurationFallsBackToFour() {
        XCTAssertEqual(DoodleRules.sanitisedDrawSeconds(1), 4)
        XCTAssertEqual(DoodleRules.sanitisedDrawSeconds(6), 4)
        XCTAssertEqual(DoodleRules.sanitisedDrawSeconds(3), 3)
    }
}

/// The room remembers a name after the person goes.
///
/// Presence and identity are two different things, and the room used to have
/// only the first: somebody leaving removed their roster entry, and the results
/// then called them by their short id. `names/{shortID}` is the memory.
final class DoodleNameTests: XCTestCase {

    func testTheNameOutlivesTheRosterEntry() {
        let snapshot = DoodleSnapshot(meta: ["seed": 1],
                                      players: [:],
                                      names: ["aaaa1111": "Alex", "bbbb2222": "Sam"],
                                      done: nil,
                                      guesses: nil)

        XCTAssertEqual(snapshot.playerCount, 0, "nobody is here")
        XCTAssertEqual(snapshot.name(of: "aaaa1111"), "Alex")
        XCTAssertEqual(snapshot.name(of: "bbbb2222"), "Sam")
    }

    func testTheRosterWinsWhileSomebodyIsStillHere() {
        let snapshot = DoodleSnapshot(meta: ["seed": 1],
                                      players: ["aaaa1111": ["name": "Alexandra"]],
                                      names: ["aaaa1111": "Alex"],
                                      done: nil,
                                      guesses: nil)

        XCTAssertEqual(snapshot.name(of: "aaaa1111"), "Alexandra",
                       "the name they are using now is the one to show")
    }

    func testANameNobodyWroteIsStillSomething() {
        let snapshot = DoodleSnapshot(meta: ["seed": 1], players: nil, names: nil,
                                      done: nil, guesses: nil)
        XCTAssertNil(snapshot.name(of: "cccc3333"))
    }
}

/// The player's own copy of the pictures they drew.
///
/// The room's copy travels over the network, and the network is exactly what
/// failed in the note this exists for: one unsent picture kept that player in
/// "still drawing" while the rest of the room waited. The local copy is written
/// as each word ends and is what the uploads retry from.
final class DoodleDrawingStoreTests: XCTestCase {

    private var root: URL!
    private var store: DoodleDrawingStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DoodleDrawingStoreTests-\(UUID().uuidString)")
        store = DoodleDrawingStore(root: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func drawing(_ byte: UInt8) -> DoodleDrawing {
        DoodleDrawing(data: Data([byte]), width: 100, height: 80, format: .png)
    }

    func testASavedDrawingComesBackAsItWentIn() throws {
        store.save(drawing(7), gameID: "tram-puff", word: 3)

        let loaded = try XCTUnwrap(store.load(gameID: "tram-puff", word: 3))
        XCTAssertEqual(loaded.data, Data([7]))
        XCTAssertEqual(loaded.width, 100)
        XCTAssertEqual(loaded.height, 80)
        XCTAssertEqual(loaded.format, .png)
    }

    func testOnlyTheUnsavedWordsArePending() {
        store.save(drawing(1), gameID: "tram-puff", word: 0)
        store.save(drawing(2), gameID: "tram-puff", word: 1)
        store.save(drawing(3), gameID: "other-room", word: 2)

        XCTAssertEqual(Set(store.pending(gameID: "tram-puff").keys), [0, 1])
    }

    func testAnUploadedDrawingIsForgotten() {
        store.save(drawing(1), gameID: "tram-puff", word: 0)
        store.delete(gameID: "tram-puff", word: 0)

        XCTAssertNil(store.load(gameID: "tram-puff", word: 0))
        XCTAssertTrue(store.pending(gameID: "tram-puff").isEmpty)
    }

    func testLeavingTakesTheWholeRoomWithIt() {
        store.save(drawing(1), gameID: "tram-puff", word: 0)
        store.save(drawing(2), gameID: "tram-puff", word: 1)

        store.clear(gameID: "tram-puff")

        XCTAssertTrue(store.pending(gameID: "tram-puff").isEmpty)
    }

    func testTheNewestDrawingForAWordWins() {
        store.save(drawing(1), gameID: "tram-puff", word: 0)
        store.save(drawing(9), gameID: "tram-puff", word: 0)

        XCTAssertEqual(store.load(gameID: "tram-puff", word: 0)?.data, Data([9]))
    }
}

final class DoodleSettingsTests: XCTestCase {

    func testGuessesAreReadWhenFirebaseReturnsTheWordNodeAsAnArray() {
        let entries: [Any] = [
            ["text": "guitar", "artist": "bbbb2222", "createdAt": 1],
            NSNull(),
            ["text": "tree", "artist": "bbbb2222", "createdAt": 2],
        ]
        let snapshot = DoodleSnapshot(meta: ["seed": 1],
                                      players: ["aaaa1111": ["name": "Alex"]], names: nil, done: nil,
                                      guesses: ["aaaa1111": entries])
        XCTAssertEqual(snapshot.guesses["aaaa1111"]?.count, 2)
        XCTAssertEqual(snapshot.guesses["aaaa1111"]?[0]?.text, "guitar")
        XCTAssertEqual(snapshot.guesses["aaaa1111"]?[2]?.text, "tree")
    }

    func testTheRoomCarriesItsDrawTimeInTheSnapshot() {
        let set = DoodleSnapshot(meta: ["seed": 1, "drawSeconds": 3],
                                 players: nil, names: nil, done: nil, guesses: nil)
        XCTAssertEqual(set.drawSeconds, 3)

        let missing = DoodleSnapshot(meta: ["seed": 1], players: nil, names: nil, done: nil, guesses: nil)
        XCTAssertEqual(missing.drawSeconds, 4, "older rooms default to four seconds")

        let nonsense = DoodleSnapshot(meta: ["seed": 1, "drawSeconds": 99],
                                      players: nil, names: nil, done: nil, guesses: nil)
        XCTAssertEqual(nonsense.drawSeconds, 4)
    }
}

/// The dealing is the part with rules that are easy to get subtly wrong: every
/// drawing must be used once, nobody may see their own, and the freshest words
/// must not arrive first.
final class DoodlePlanTests: XCTestCase {

    private let players = ["aaaa1111", "bbbb2222", "cccc3333", "dddd4444"]

    private func plan(playerCount: Int = 4, seed: UInt32 = 99) -> DoodlePlan {
        let names = Array(players.prefix(playerCount))
        return DoodlePlan.make(seed: seed,
                               roster: names,
                               guessers: names,
                               words: DoodleWords.draw(seed: seed))!
    }

    func testEveryPlayerGetsEveryWordOnce() {
        let plan = plan()
        XCTAssertEqual(plan.order.count, DoodleRules.wordCount)
        XCTAssertEqual(Set(plan.order).count, DoodleRules.wordCount)
        for player in plan.players {
            XCTAssertEqual(plan.orders[player], plan.order)
        }
    }

    func testTheRoomFollowsOneSharedWordOrder() {
        let plan = plan()
        let first = plan.orders[plan.players[0]]!
        for player in plan.players {
            XCTAssertEqual(plan.orders[player], first,
                           "the example is everyone seeing word 3, then word 7")
        }
    }

    func testNobodySeesTheirOwnDrawing() {
        let plan = plan()
        for word in 0..<DoodleRules.wordCount {
            let mapping = plan.artists[word]!
            XCTAssertEqual(mapping.count, plan.players.count)
            for (guesser, artist) in mapping {
                XCTAssertNotEqual(guesser, artist, "word \(word)")
            }
            XCTAssertEqual(Set(mapping.values), Set(plan.players),
                           "every drawing for word \(word) must be dealt exactly once")
        }
    }

    func testTheFreshestWordsAreNotTheFirstTwoGuesses() {
        let plan = plan()
        XCTAssertFalse(plan.order.prefix(2).contains(DoodleRules.wordCount - 1))
        XCTAssertFalse(plan.order.prefix(2).contains(DoodleRules.wordCount - 2))
    }

    func testTheSameSeedBuildsTheSamePlan() {
        XCTAssertEqual(plan(seed: 7), plan(seed: 7))
    }

    func testTwoPlayersAlwaysSwap() {
        let plan = plan(playerCount: 2)
        for word in 0..<DoodleRules.wordCount {
            let mapping = plan.artists[word]!
            XCTAssertEqual(mapping["aaaa1111"], "bbbb2222")
            XCTAssertEqual(mapping["bbbb2222"], "aaaa1111")
        }
    }

    /// Somebody who left is still one of the round's artists: their pictures
    /// are dealt to the people who stayed, and the round goes on without them.
    func testThePicturesOfSomebodyWhoLeftAreStillDealt() {
        let guessers = ["aaaa1111", "bbbb2222", "cccc3333"]
        let plan = DoodlePlan.make(seed: 99,
                                   roster: players,
                                   guessers: guessers,
                                   words: DoodleWords.draw(seed: 99))!

        XCTAssertEqual(plan.players, guessers)
        XCTAssertEqual(plan.order.count, DoodleRules.wordCount,
                       "every guesser still gets every word")

        var seen: Set<String> = []
        for word in 0..<DoodleRules.wordCount {
            let artists = plan.artists[word] ?? [:]
            XCTAssertEqual(Set(artists.values).count, artists.count,
                           "two guessers must not be shown the same picture for word \(word)")
            for (guesser, artist) in artists {
                XCTAssertNotEqual(artist, guesser, "nobody sees their own drawing")
                seen.insert(artist)
            }
        }
        XCTAssertTrue(seen.contains("dddd4444"),
                      "the player who left drew pictures; they should still be seen")
    }

    func testOnePlayerCanPlayAlone() {
        let solo = "solo1234"
        let plan = DoodlePlan.make(seed: 1, roster: [solo], guessers: [solo],
                                   words: DoodleWords.all)
        XCTAssertNotNil(plan)
        XCTAssertEqual(plan?.order.count, DoodleRules.wordCount)
        XCTAssertEqual(plan?.sequence(for: solo).count, DoodleRules.wordCount)
        for word in 0..<DoodleRules.wordCount {
            XCTAssertEqual(plan?.artists[word]?[solo], solo,
                           "alone, the only picture is your own")
        }
    }
}

final class DoodleScoringTests: XCTestCase {

    private let seed: UInt32 = 123

    private func plan() -> DoodlePlan {
        DoodlePlan.make(seed: seed,
                        roster: ["aaaa1111", "bbbb2222", "cccc3333"],
                        guessers: ["aaaa1111", "bbbb2222", "cccc3333"],
                        words: DoodleWords.draw(seed: seed))!
    }

    func testACorrectGuessScoresForBothPeople() {
        let plan = plan()
        let player = "aaaa1111"
        var guesses: [String: [Int: DoodleGuess]] = [:]

        for (word, artist) in plan.sequence(for: player) {
            guesses[player, default: [:]][word] = DoodleGuess(text: plan.words[word],
                                                               artist: artist,
                                                               createdAt: 0)
        }

        let table = DoodleScoring.standings(
            plan: plan,
            guesses: guesses,
            names: ["aaaa1111": "Alex", "bbbb2222": "Sam", "cccc3333": "Jo"],
            me: player
        )
        let alex = table.first { $0.playerID == player }!
        XCTAssertEqual(alex.guesses, DoodleRules.wordCount)
        XCTAssertEqual(alex.total, DoodleRules.wordCount)

        // Every artist Alex understood gets two points for each drawing,
        // however many of their drawings Alex happened to see.
        let expected = Dictionary(grouping: plan.sequence(for: player), by: \.artist)
            .mapValues { $0.count * 2 }
        for (artist, points) in expected {
            XCTAssertEqual(table.first { $0.playerID == artist }?.artistPoints, points)
        }
    }

    /// Firebase returns a complete word node as an array with NSNull holes.
    /// Reading only dictionaries emptied every guess and the final score was 0.
    func testGuessesDeliveredAsAnArrayStillScore() {
        let plan = plan()
        let player = "aaaa1111"
        var entries: [Any] = Array(repeating: NSNull(), count: DoodleRules.wordCount)

        for (word, artist) in plan.sequence(for: player) {
            entries[word] = ["text": plan.words[word], "artist": artist, "createdAt": 1]
        }

        let snapshot = DoodleSnapshot(meta: ["seed": 123],
                                      players: nil, names: nil, done: nil,
                                      guesses: [player: entries])
        XCTAssertEqual(snapshot.guesses[player]?.count, DoodleRules.wordCount)

        let table = DoodleScoring.standings(plan: plan,
                                            guesses: snapshot.guesses,
                                            names: ["aaaa1111": "Alex"],
                                            me: player)
        XCTAssertEqual(table.first { $0.playerID == player }?.guesses, DoodleRules.wordCount)
        let expected = Dictionary(grouping: plan.sequence(for: player), by: \.artist)
            .mapValues { $0.count * 2 }
        for (artist, points) in expected {
            XCTAssertEqual(table.first { $0.playerID == artist }?.artistPoints, points)
        }
    }

    func testAWrongGuessScoresNothing() {
        let plan = plan()
        let guesses = ["aaaa1111": [0: DoodleGuess(text: "nonsense", artist: "bbbb2222", createdAt: 0)]]
        let table = DoodleScoring.standings(plan: plan,
                                            guesses: guesses,
                                            names: [:],
                                            me: nil)
        XCTAssertTrue(table.allSatisfy { $0.total == 0 })
    }

    func testAloneACorrectGuessIsOnePoint() {
        let solo = "solo1234"
        let plan = DoodlePlan.make(seed: 7, roster: [solo], guessers: [solo],
                                   words: DoodleWords.draw(seed: 7))!
        var guesses: [String: [Int: DoodleGuess]] = [:]
        for (word, artist) in plan.sequence(for: solo) {
            guesses[solo, default: [:]][word] = DoodleGuess(text: plan.words[word],
                                                             artist: artist,
                                                             createdAt: 0)
        }
        let table = DoodleScoring.standings(plan: plan, guesses: guesses,
                                            names: [solo: "Solo"], me: solo)
        XCTAssertEqual(table.count, 1)
        XCTAssertEqual(table[0].total, DoodleRules.wordCount)
        XCTAssertEqual(table[0].guesses, DoodleRules.wordCount)
        XCTAssertEqual(table[0].artistPoints, 0)
    }

    func testTheRankingPutsTheHighestScoreFirstAndTiesLevel() {
        let plan = plan()
        let names = ["aaaa1111": "Alex", "bbbb2222": "Sam", "cccc3333": "Jo"]
        let empty = DoodleScoring.standings(plan: plan, guesses: [:], names: names, me: nil)
        XCTAssertTrue(empty.allSatisfy { $0.rank == 1 }, "an empty game is a three-way tie")

        // Give Alex one correct guess: Alex gets 1, the artist gets 2, so the
        // artist is alone at the top.
        let sequence = plan.sequence(for: "aaaa1111")
        let correct = sequence[0]
        let guesses = ["aaaa1111": [correct.word: DoodleGuess(text: plan.words[correct.word],
                                                              artist: correct.artist,
                                                              createdAt: 0)]]
        let table = DoodleScoring.standings(plan: plan, guesses: guesses, names: names, me: nil)
        XCTAssertEqual(table.first?.total, 2)
        XCTAssertEqual(table.first?.artistPoints, 2)
        XCTAssertEqual(table.first?.playerID, correct.artist)
        XCTAssertEqual(table.first { $0.playerID == "aaaa1111" }?.total, 1)
        XCTAssertEqual(table.filter { $0.rank == 1 }.count, 1)
    }
}

/// The room against the real database.
///
/// Rules are half of this game: a drawing that the rules refuse, or a phase
/// write that is silently denied, would only show up on two phones in a room.
/// This posts a throwaway room and walks the writes, and is skipped when there
/// is no Firebase configuration. The room is left for the nightly prune, as the
/// other presence tests do.
@MainActor
final class DoodleServiceTests: XCTestCase {

    func testARoomCanBeCreatedDrawnGuessedAndLeft() async throws {
        let service = DoodleService.shared
        try XCTSkipUnless(service.isAvailable, "needs a configured Firebase project")

        let room = GameCode.make()
        let playerID = PlayerIdentity.id
        let short = DoodleService.shortID(playerID: playerID, gameID: room)

        try await service.createGame(gameID: room,
                                     seed: 12_345,
                                     creatorName: "Doodle Tester",
                                     playerID: playerID)

        // A name is written when a player joins, and it is the room's from then
        // on: leaving takes the presence, not the name. The results used to
        // print the short id of anybody who had gone.
        try await service.joinGame(gameID: room, playerID: playerID, name: "Doodle Tester")

        let drawing = DoodleDrawing(data: PKDrawing().dataRepresentation(),
                                    width: 300,
                                    height: 300)
        try await service.uploadDrawing(gameID: room,
                                        playerID: playerID,
                                        wordIndex: 0,
                                        drawing: drawing)
        let remembered = try await service.storedName(gameID: room, playerID: playerID)
        XCTAssertEqual(remembered, "Doodle Tester")

        let fetched = try await service.fetchDrawing(gameID: room, artist: short, wordIndex: 0)
        XCTAssertEqual(fetched.format, .png)
        XCTAssertEqual(fetched.width, 300)

        try await service.startDrawing(gameID: room, roster: [short])
        try await service.markDrawingDone(gameID: room, playerID: playerID)
        try await service.startGuessing(gameID: room, guessers: [short])
        try await service.submitGuess(gameID: room,
                                      playerID: playerID,
                                      wordIndex: 0,
                                      text: "dog",
                                      artist: short)
        try await service.markGuessingDone(gameID: room, playerID: playerID)

        service.removePresence(gameID: room, playerID: playerID)
        let afterLeaving = try await service.storedName(gameID: room, playerID: playerID)
        XCTAssertEqual(afterLeaving, "Doodle Tester",
                       "the name outlives the roster entry")
    }
}
