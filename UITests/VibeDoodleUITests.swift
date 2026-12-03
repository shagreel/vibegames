import XCTest

/// The new game's front door: it is on the hub, it opens, and a room can be
/// made. The drawing clock and the dealing are unit-tested; what needs a running
/// app is the navigation and the live room creation.
final class VibeDoodleUITests: XCTestCase {

    func testTheDoodleLobbyCreatesARoomAndWaitsForPlayers() throws {
        let app = XCUIApplication()
        app.launch(withName: "Tester")
        dismissNamePromptIfPresent(app)

        let tile = app.descendants(matching: .any)["game.vibe-doodle"].firstMatch
        for _ in 0..<4 where !tile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(tile.waitForExistence(timeout: backendTimeout))
        tile.tap()

        let create = app.buttons["doodle.createGame"]
        XCTAssertTrue(create.waitForExistence(timeout: 10),
                      "the Vibe Doodle lobby should offer Start a game")
        XCTAssertTrue(app.textFields["doodle.joinField"].exists,
                      "and a code field to join somebody else")

        create.tap()

        let code = app.descendants(matching: .any)["doodle.code"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: backendTimeout),
                      "creating a room should show its code")
        guard let room = RoomSetup.code(from: code.label) else {
            return XCTFail("Could not read the room code from \(code.label)")
        }

        let display = room.replacingOccurrences(of: "-", with: " ").uppercased()
        let headerCode = app.staticTexts
            .containing(NSPredicate(format: "label CONTAINS %@", "code \(display)"))
            .firstMatch
        XCTAssertTrue(headerCode.waitForExistence(timeout: 5),
                      "the two-word room code should be in the header subtitle")

        let settings = app.buttons["doodle.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))

        // Sharing is the header's, as it is in every other game: the same bare
        // icon, in the corner beside the heart and the settings sliders. It is
        // not a capsule of its own down beside the code, which is where Doodle
        // used to keep it.
        let share = app.buttons["doodle.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 10),
                      "the header should carry the same share button as the other games")
        XCTAssertEqual(share.frame.midY, settings.frame.midY, accuracy: 8,
                       "the share button belongs in the header row, not below it")
        XCTAssertLessThan(share.frame.maxX, app.frame.maxX + 1,
                          "the corner is hard right, so share never runs off screen")

        settings.tap()

        let four = app.buttons["doodle.drawSeconds.4"]
        XCTAssertTrue(four.waitForExistence(timeout: 10))
        XCTAssertTrue(four.isSelected, "four seconds is the default")

        let three = app.buttons["doodle.drawSeconds.3"]
        three.tap()
        app.buttons["doodleSettings.done"].tap()

        let saved = RoomSetup.waitFor(path: "doodle/\(room)/meta/drawSeconds") {
            ($0 as? NSNumber)?.intValue == 3
        }
        XCTAssertEqual((saved as? NSNumber)?.intValue, 3,
                       "the host's draw-time choice should reach the room")

        let players = app.descendants(matching: .any)["doodle.players"].firstMatch
        XCTAssertTrue(players.waitForExistence(timeout: backendTimeout))
        XCTAssertTrue(app.staticTexts["Tester"].exists, "the host is in the roster")

        let start = app.buttons["doodle.startDrawing"]
        XCTAssertTrue(start.exists)
        XCTAssertTrue(start.isEnabled, "one player can draw and then guess their own pictures")
    }
}

extension VibeDoodleUITests {

    /// The drawing half needs a second player only to make Start available; the
    /// second player's drawings are not needed to watch the clock and the lock
    /// cue, which is what this pins down.
    func testDrawingShowsAWordThenLocksTheCanvasForThePause() throws {
        let app = XCUIApplication()
        app.launch(withName: "Tester")
        dismissNamePromptIfPresent(app)

        let tile = app.descendants(matching: .any)["game.vibe-doodle"].firstMatch
        for _ in 0..<4 where !tile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(tile.waitForExistence(timeout: backendTimeout))
        tile.tap()

        let create = app.buttons["doodle.createGame"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()

        let code = app.descendants(matching: .any)["doodle.code"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: backendTimeout))
        guard let room = RoomSetup.code(from: code.label),
              let host = RoomSetup.read(path: "doodle/\(room)/meta/host") as? String else {
            return XCTFail("Could not read the room code from \(code.label)")
        }

        // A second person in the roster. The room's rules only require a name
        // and a join time.
        XCTAssertTrue(RoomSetup.write(path: "doodle/\(room)/players/bbbb2222",
                                      value: ["name": "Second",
                                              "joinedAt": Int(Date().timeIntervalSince1970 * 1000)]))

        let start = app.buttons["doodle.startDrawing"]
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"),
                                evaluatedWith: start)
        wait(for: [ready], timeout: backendTimeout)
        start.tap()

        // Wait for the live window itself. Waiting separately for the word, the
        // cue and the canvas costs about a second each on an iPad simulator,
        // which was enough to spend the whole four-second window before the
        // drag started.
        let word = app.descendants(matching: .any)["doodle.word"].firstMatch
        let cue = app.descendants(matching: .any)["doodle.cue"].firstMatch
        let live = expectation(for: NSPredicate(format: "label == 'DRAW'"),
                               evaluatedWith: cue)
        wait(for: [live], timeout: 10)

        // Draw a short stroke on the canvas while the window is live.
        let canvas = app.descendants(matching: .any)["doodle.canvas"].firstMatch
        XCTAssertTrue(canvas.exists)
        XCTAssertTrue(canvas.isHittable, "the drawing canvas should be touchable")
        let firstWord = word.label
        XCTAssertFalse(firstWord.isEmpty)
        XCTAssertNotEqual(firstWord, "GET READY")
        let from = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        let to = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.65))
        from.press(forDuration: 0.1, thenDragTo: to)

        let stopped = expectation(for: NSPredicate(format: "label == 'STOP'"),
                                  evaluatedWith: cue)
        wait(for: [stopped], timeout: 9)
        XCTAssertTrue(app.descendants(matching: .any)["doodle.stopCue"].firstMatch.exists,
                      "the canvas should say STOP for the locked second")

        let stored = RoomSetup.waitFor(path: "doodle/\(room)/drawings/\(host)/0") {
            (($0 as? [String: Any])?["data"] as? String)?.count ?? 0 > 56
        }
        XCTAssertGreaterThan((((stored as? [String: Any])?["data"] as? String)?.count) ?? 0, 56,
                             "the stroke on the canvas should have reached the room")

        let nextWord = expectation(for: NSPredicate(format: "label != %@", firstWord),
                                   evaluatedWith: word)
        wait(for: [nextWord], timeout: 3)
        XCTAssertEqual(cue.label, "DRAW", "the next word should open the canvas again")
    }
}

extension VibeDoodleUITests {

    /// Phase 2, staged from the outside: the app has drawn one picture, so that
    /// picture is copied into the second player's slot for every word and the
    /// room is moved to guessing. The app then has to deal, fetch and render a
    /// picture without seeing the word.
    func testGuessingShowsADrawingAndTakesATypedAnswer() throws {
        let app = XCUIApplication()
        app.launch(withName: "Tester")
        dismissNamePromptIfPresent(app)

        let tile = app.descendants(matching: .any)["game.vibe-doodle"].firstMatch
        for _ in 0..<4 where !tile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(tile.waitForExistence(timeout: backendTimeout))
        tile.tap()

        let create = app.buttons["doodle.createGame"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()

        let code = app.descendants(matching: .any)["doodle.code"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: backendTimeout))
        guard let room = RoomSetup.code(from: code.label),
              let host = RoomSetup.read(path: "doodle/\(room)/meta/host") as? String else {
            return XCTFail("Could not read the room")
        }

        XCTAssertTrue(RoomSetup.write(path: "doodle/\(room)/players/bbbb2222",
                                      value: ["name": "Second",
                                              "joinedAt": Int(Date().timeIntervalSince1970 * 1000)]))

        let start = app.buttons["doodle.startDrawing"]
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"),
                                evaluatedWith: start)
        wait(for: [ready], timeout: backendTimeout)
        start.tap()

        let cue = app.descendants(matching: .any)["doodle.cue"].firstMatch
        let canvas = app.descendants(matching: .any)["doodle.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let from = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        let to = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.65))
        from.press(forDuration: 0.1, thenDragTo: to)

        let stopped = expectation(for: NSPredicate(format: "label == 'STOP'"),
                                  evaluatedWith: cue)
        wait(for: [stopped], timeout: 9)

        // The host has uploaded word 0 by now. Use that real drawing for the
        // second player's whole set; the picture's content does not matter, only
        // that it is a valid PencilKit document the guesser can render.
        let stored = RoomSetup.waitFor(path: "doodle/\(room)/drawings/\(host)/0") {
            ($0 as? [String: Any])?["data"] is String
        }
        guard let drawing = stored as? [String: Any] else {
            return XCTFail("The host's first drawing was not uploaded")
        }

        for word in 0..<15 {
            XCTAssertTrue(RoomSetup.write(path: "doodle/\(room)/drawings/bbbb2222/\(word)",
                                          value: drawing),
                          "could not write the second player's drawing \(word)")
        }

        let now = Int(Date().timeIntervalSince1970 * 1000)
        XCTAssertTrue(RoomSetup.patch(path: "doodle/\(room)/meta",
                                      value: ["phase": "guessing",
                                              "guessStartedAt": now,
                                              "guessers": "\(host),bbbb2222"]))

        let field = app.textFields["doodle.guessField"]
        XCTAssertTrue(field.waitForExistence(timeout: 20),
                      "the room should move to the guessing screen")
        XCTAssertTrue(app.descendants(matching: .any)["doodle.guessImage"]
                        .firstMatch.waitForExistence(timeout: 15),
                      "the picture should load before there is anything to guess")

        field.tap()
        field.typeText("nonsense")
        app.buttons["doodle.guessSubmit"].tap()

        XCTAssertTrue(app.descendants(matching: .any)["doodle.guessResult"]
                        .firstMatch.waitForExistence(timeout: 10),
                      "a guess should produce a result")
        XCTAssertTrue(app.descendants(matching: .any)["doodle.guessNext"].firstMatch.exists)
    }
}

extension VibeDoodleUITests {

    /// The full drawing phase, including the fifteen uploads and the host's
    /// start-guessing hand-off. It takes the real ninety seconds; there is no
    /// useful way to shorten the clock without testing a different game.
    func testTheWholeDrawingPhaseCompletesAndHandsOverToGuessing() throws {
        let app = XCUIApplication()
        app.launch(withName: "Tester")
        dismissNamePromptIfPresent(app)

        let tile = app.descendants(matching: .any)["game.vibe-doodle"].firstMatch
        for _ in 0..<4 where !tile.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(tile.waitForExistence(timeout: backendTimeout))
        tile.tap()

        let create = app.buttons["doodle.createGame"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()

        let code = app.descendants(matching: .any)["doodle.code"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: backendTimeout))
        guard let room = RoomSetup.code(from: code.label),
              let host = RoomSetup.read(path: "doodle/\(room)/meta/host") as? String else {
            return XCTFail("Could not read the room")
        }

        XCTAssertTrue(RoomSetup.write(path: "doodle/\(room)/players/bbbb2222",
                                      value: ["name": "Second",
                                              "joinedAt": Int(Date().timeIntervalSince1970 * 1000)]))

        let start = app.buttons["doodle.startDrawing"]
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"),
                                evaluatedWith: start)
        wait(for: [ready], timeout: backendTimeout)
        start.tap()

        // The app has to be left alone for the whole round. The button only
        // appears once all fifteen uploads and the done write have finished.
        let handOver = app.buttons["doodle.startGuessing"]
        XCTAssertTrue(handOver.waitForExistence(timeout: 120),
                      "the drawing phase should finish and show the host hand-over")

        for word in 0..<15 {
            guard let drawing = RoomSetup.read(path: "doodle/\(room)/drawings/\(host)/\(word)") as? [String: Any] else {
                return XCTFail("missing uploaded drawing \(word)")
            }
            XCTAssertTrue(RoomSetup.write(path: "doodle/\(room)/drawings/bbbb2222/\(word)",
                                          value: drawing))
        }
        XCTAssertTrue(RoomSetup.write(path: "doodle/\(room)/done/drawing/bbbb2222", value: true))

        let canStart = expectation(for: NSPredicate(format: "isEnabled == true"),
                                   evaluatedWith: handOver)
        wait(for: [canStart], timeout: backendTimeout)
        handOver.tap()

        XCTAssertTrue(app.textFields["doodle.guessField"].waitForExistence(timeout: 20),
                      "starting guessing should open the picture screen")
        XCTAssertTrue(app.descendants(matching: .any)["doodle.blankDrawing"]
                        .firstMatch.waitForExistence(timeout: 15),
                      "an untouched canvas should say so rather than showing a white square")
    }
}
