import Foundation

/// The player's own order for the games on the hub.
///
/// The catalog is the source of truth for the games themselves; this only keeps
/// their ids in the order the player dragged them into. A game added in a later
/// build, or an id that no longer exists, is handled without losing the rest of
/// the arrangement.
enum GameOrder {
    static let defaultsKey = "vibegames.gameOrder"

    /// The catalog in the saved order, with new games appended and unknown ids
    /// ignored.
    static func ordered(_ catalog: [GameEntry], savedIDs: [String]) -> [GameEntry] {
        var byID: [String: GameEntry] = [:]
        for entry in catalog { byID[entry.id] = entry }

        var seen = Set<String>()
        var result: [GameEntry] = []
        for id in savedIDs {
            guard let entry = byID[id], seen.insert(id).inserted else { continue }
            result.append(entry)
        }
        for entry in catalog where !seen.contains(entry.id) {
            result.append(entry)
        }
        return result
    }

    static func load(from defaults: UserDefaults = .standard,
                     catalog: [GameEntry] = GameEntry.all) -> [GameEntry] {
        let ids = savedIDs(from: defaults)
        return ordered(catalog, savedIDs: ids)
    }

    static func save(_ entries: [GameEntry], to defaults: UserDefaults = .standard) {
        defaults.set(entries.map(\.id), forKey: defaultsKey)
    }

    /// Test launches can pass a comma-separated order through the argument
    /// domain, which also makes it easy to start a test from the default order.
    private static func savedIDs(from defaults: UserDefaults) -> [String] {
        if let ids = defaults.stringArray(forKey: defaultsKey) {
            return ids
        }
        guard let raw = defaults.string(forKey: defaultsKey), !raw.isEmpty else {
            return []
        }
        return raw.split(separator: ",").map(String.init)
    }
}
