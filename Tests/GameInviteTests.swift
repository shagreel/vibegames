import XCTest
@testable import VibeGames

/// The invitation sent from a shared game.
///
/// It carries a link into the browser version, so the words and the address have
/// to agree with what the website actually serves — a path that is right on the
/// phone and wrong in the link is a person clicking a 404.
final class GameInviteTests: XCTestCase {

    /// `web/src/App.tsx` routes exactly these. Changing one without the other is
    /// the mistake this test is for. Every game is in the browser now, Doodle
    /// included, so every game is here.
    private let routes: [(game: AppAnalytics.Game, path: String)] = [
        (.five, "five"),
        (.words, "words"),
        (.sudoku, "sudoku"),
        (.trio, "trio"),
        (.blurt, "blurt"),
        (.ten, "ten"),
        (.doodle, "doodle"),
    ]

    func testEveryGameUsesTheRouteTheWebsiteServes() {
        for (game, path) in routes {
            XCTAssertEqual(GameInvite.path(for: game), path, "\(game.title) should live at /\(path)")
        }
    }

    /// A game added to the app and forgotten here would ship with an invitation
    /// that points at nothing. This is the list saying so.
    func testTheRouteTableCoversEveryGame() {
        XCTAssertEqual(Set(routes.map(\.game)), Set(AppAnalytics.Game.allCases),
                       "every game needs a route in this table")
    }

    func testTheInviteCarriesTheRoomAsALinkAndACode() {
        let text = GameInvite.text(game: .trio, code: "tram-puff")

        XCTAssertTrue(text.contains("https://play.vibegames.party/trio?game=tram-puff"),
                      "the link should open the game with the room in it — got: \(text)")
        XCTAssertTrue(text.contains("TRAM PUFF"),
                      "and the code should still be there for anybody using the app — got: \(text)")
    }

    /// Every game's message, not just the one with a test of its own: a game
    /// added without a link would be an invitation to install something.
    func testEveryGamesInviteLinksToItsOwnRoom() {
        for (game, path) in routes {
            let text = GameInvite.text(game: game, code: "tram-puff")

            XCTAssertTrue(text.contains("https://play.vibegames.party/\(path)?game=tram-puff"),
                          "\(game.title) should invite with a link — got: \(text)")
            XCTAssertTrue(text.contains("TRAM PUFF"),
                          "\(game.title) should invite with a code — got: \(text)")
        }
    }

    /// The link is the point: `?game=` is how the browser joins, and the two
    /// words are how a person joins from the app.
    func testEveryGamesLinkOpensItsOwnRoom() {
        for (game, path) in routes {
            XCTAssertEqual(GameInvite.link(game: game, code: "tram-puff"),
                           "https://play.vibegames.party/\(path)?game=tram-puff")
        }
    }
}
