import XCTest
@testable import VibeGames

final class GameOrderTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "GameOrderTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testAnEmptySavedOrderIsTheCatalogOrder() {
        XCTAssertEqual(GameOrder.load(from: defaults).map(\.id),
                       GameEntry.all.map(\.id))
    }

    func testASavedOrderWins() {
        let saved = ["vibe-doodle", "vibe-five", "vibe-words"]
        defaults.set(saved, forKey: GameOrder.defaultsKey)

        XCTAssertEqual(Array(GameOrder.load(from: defaults).map(\.id).prefix(3)),
                       saved)
    }

    func testNewGamesAreAppendedAndUnknownOrRepeatedIdsIgnored() {
        let saved = ["vibe-doodle", "not-a-game", "vibe-doodle", "vibe-five"]
        let catalog = GameEntry.all
        let ordered = GameOrder.ordered(catalog, savedIDs: saved)

        XCTAssertEqual(ordered.prefix(2).map(\.id), ["vibe-doodle", "vibe-five"])
        XCTAssertEqual(Set(ordered.map(\.id)).count, catalog.count)
        XCTAssertEqual(ordered.count, catalog.count)
        XCTAssertEqual(ordered.suffix(catalog.count - 2).map(\.id),
                       catalog.map(\.id).filter { !["vibe-doodle", "vibe-five"].contains($0) })
    }

    func testSaveThenLoadKeepsTheArrangement() {
        let reordered = Array(GameEntry.all.reversed())
        GameOrder.save(reordered, to: defaults)

        XCTAssertEqual(GameOrder.load(from: defaults).map(\.id),
                       reordered.map(\.id))
    }

    func testACommaSeparatedOrderFromLaunchArgumentsIsAccepted() {
        defaults.set("vibe-doodle,vibe-five", forKey: GameOrder.defaultsKey)
        // Test launches can pass the order as a launch argument.
        XCTAssertEqual(Array(GameOrder.load(from: defaults).map(\.id).prefix(2)),
                       ["vibe-doodle", "vibe-five"])
    }
}
