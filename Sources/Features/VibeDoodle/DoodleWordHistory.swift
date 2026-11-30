import Foundation

/// The words this device has drawn recently, used to keep a new round from
/// repeating them.
///
/// The list is deliberately local: the host uses it when choosing the room's
/// seed, and every device derives the same words from that seed. No extra room
/// state is needed, and a player who joins somebody else's game does not change
/// the words the host selected.
struct DoodleWordHistory {
    /// Keep three rounds' worth. With a bank this size there is plenty left to
    /// choose from, and three rounds is long enough that a word does not come
    /// back in the same session.
    static let roundsKept = 3
    static let limit = roundsKept * DoodleRules.wordCount

    private static let key = "doodle.recentWords"

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var words: [String] {
        defaults.stringArray(forKey: Self.key) ?? []
    }

    /// Adds a round to the front of the history, then trims the oldest words.
    func remember(_ newWords: [String]) {
        guard !newWords.isEmpty else { return }
        let merged = newWords + words
        var seen = Set<String>()
        let unique = merged.filter { seen.insert($0).inserted }
        defaults.set(Array(unique.prefix(Self.limit)), forKey: Self.key)
    }

    func reset() {
        defaults.removeObject(forKey: Self.key)
    }
}
