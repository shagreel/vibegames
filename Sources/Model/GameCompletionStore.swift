import Foundation

/// Which games this device has played all the way to the end.
///
/// The hub uses this to take a game's NEW badge down. It is deliberately
/// separate from the analytics events: completing a solo round with no network
/// still counts, and the badge should not depend on a Firebase call succeeding.
enum GameCompletionStore {
    static let defaultsKey = "vibegames.completedGames"
    /// Posted when a completion is recorded, so the hub can take a NEW badge
    /// down while it is still underneath the game in the navigation stack.
    static let didChange = Notification.Name("vibegames.gameCompletionChanged")

    static func completed(from defaults: UserDefaults = .standard) -> Set<String> {
        if let ids = defaults.stringArray(forKey: defaultsKey) {
            return Set(ids)
        }
        // Test launches can pass a comma-separated list through the argument
        // domain, the same way the hub's game order does.
        guard let raw = defaults.string(forKey: defaultsKey), !raw.isEmpty else {
            return []
        }
        return Set(raw.split(separator: ",").map(String.init))
    }

    static func hasCompleted(_ gameID: String,
                             from defaults: UserDefaults = .standard) -> Bool {
        completed(from: defaults).contains(gameID)
    }

    static func markCompleted(_ gameID: String,
                              in defaults: UserDefaults = .standard) {
        var ids = completed(from: defaults)
        guard ids.insert(gameID).inserted else { return }
        defaults.set(ids.sorted(), forKey: defaultsKey)
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
