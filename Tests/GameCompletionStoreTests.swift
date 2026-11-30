import XCTest
@testable import VibeGames

final class GameCompletionStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "GameCompletionStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testNothingIsCompletedAtFirst() {
        XCTAssertTrue(GameCompletionStore.completed(from: defaults).isEmpty)
        XCTAssertFalse(GameCompletionStore.hasCompleted("vibe-doodle", from: defaults))
    }

    func testMarkingACompletionIsRememberedAndIdempotent() {
        GameCompletionStore.markCompleted("vibe-doodle", in: defaults)
        GameCompletionStore.markCompleted("vibe-doodle", in: defaults)

        XCTAssertTrue(GameCompletionStore.hasCompleted("vibe-doodle", from: defaults))
        XCTAssertEqual(GameCompletionStore.completed(from: defaults), ["vibe-doodle"])
    }

    func testTheLaunchArgumentFormIsAccepted() {
        defaults.set("vibe-doodle,vibe-five", forKey: GameCompletionStore.defaultsKey)
        XCTAssertEqual(GameCompletionStore.completed(from: defaults),
                       ["vibe-doodle", "vibe-five"])
    }

    func testTheNewestGameIsTheOneMarkedNew() {
        XCTAssertTrue(GameEntry.all.contains { $0.id == "vibe-doodle" && $0.isNew })
        XCTAssertEqual(GameEntry.all.filter(\.isNew).map(\.id), ["vibe-doodle"])
    }
}
