import Foundation

/// Who sees whose drawing, and in what order, in the guessing phase.
///
/// Every player draws all fifteen words, so every word has one drawing from each
/// player. For each word the drawings are dealt out as a derangement: every
/// guesser gets somebody else's drawing, and every drawing is used exactly once.
/// Across the fifteen words a player therefore sees fifteen different drawings,
/// one for each word, and no two players ever compete over the same picture.
///
/// The whole plan is a pure function of the room seed and the players, so it is
/// never stored. Every phone deals the same pictures without trusting the host
/// to send them.
struct DoodlePlan: Equatable {
    /// The word order everybody follows, one guess at a time. The same words in
    /// the same sequence keep the room roughly together even though each player
    /// moves at their own pace.
    let order: [Int]

    /// The order for one player. The dealing is shared, so this is the same for
    /// everybody; the accessor keeps the call sites readable.
    var orders: [String: [Int]] {
        Dictionary(uniqueKeysWithValues: players.map { ($0, order) })
    }

    /// `artists[word][guesser]` is the player who drew the picture shown.
    let artists: [Int: [String: String]]

    /// The word order, fixed for everybody because drawing happens at the same
    /// time in the same slots.
    let words: [String]

    /// The players guessing, sorted. The order is stable so every device builds
    /// the same plan.
    let players: [String]

    /// Deals the pictures.
    ///
    /// `roster` is everybody who was in the round when it started — the people
    /// whose pictures exist, which includes anybody who has since left the
    /// room. `guessers` is who is here to guess now. Keeping the two apart is
    /// what lets a picture from somebody who went to bed still be shown to the
    /// people who stayed.
    static func make(seed: UInt32,
                     roster: [String],
                     guessers: [String],
                     words: [String]) -> DoodlePlan? {
        let sorted = Array(Set(guessers)).sorted()
        let drawers = Array(Set(roster + guessers)).sorted()
        guard !sorted.isEmpty, !drawers.isEmpty,
              words.count >= DoodleRules.wordCount else { return nil }
        let count = DoodleRules.wordCount
        let roundWords = Array(words.prefix(count))

        var best: DoodlePlan?
        var bestRepeats = Int.max

        // Random deals can put the same artist in front of a player twice in a
        // row. That is allowed — with two players it is unavoidable — but with
        // more players it is an accident, so a handful of deterministic deals
        // are tried and the one with the fewest repeats is kept.
        for attempt in 0..<64 {
            var generator = SeededGenerator(seed: seed &+ UInt32(attempt) &* 7_919)
            var artists: [Int: [String: String]] = [:]
            // When somebody has left, the pictures are dealt from a fixed
            // lineup and the window walks along it, so no drawer's work can
            // fall off the end of the round. When everybody is here the lineup
            // is not used and the deal is the same one it has always been.
            let everyoneHere = drawers.count == sorted.count
            let lineup = everyoneHere ? drawers : drawers.shuffled(using: &generator)
            for word in 0..<count {
                // One player draws for themselves; there is nobody else at the
                // table, and a solo round is still a round.
                let dealt: [String]
                if drawers.count == 1 {
                    dealt = Array(repeating: drawers[0], count: sorted.count)
                } else if everyoneHere {
                    dealt = derangement(of: sorted, using: &generator)
                } else {
                    dealt = window(guessers: sorted, lineup: lineup,
                                   start: word * sorted.count)
                }
                var byGuesser: [String: String] = [:]
                for (index, guesser) in sorted.enumerated() {
                    byGuesser[guesser] = dealt[index]
                }
                artists[word] = byGuesser
            }

            let order = order(using: &generator)
            let candidate = DoodlePlan(order: order, artists: artists,
                                       words: roundWords, players: sorted)
            let repeats = candidate.artistRepeats
            if repeats < bestRepeats {
                bestRepeats = repeats
                best = candidate
            }
            if repeats == 0 { break }
        }

        return best
    }

    /// The pictures this player sees, in the order they see them.
    func sequence(for player: String) -> [(word: Int, artist: String)] {
        order.compactMap { word in
            guard let artist = artists[word]?[player] else { return nil }
            return (word, artist)
        }
    }

    /// How often a player gets the same artist twice running. Lower is better.
    var artistRepeats: Int {
        var repeats = 0
        for player in players {
            let artists = sequence(for: player).map(\.artist)
            for index in 1..<artists.count where artists[index] == artists[index - 1] {
                repeats += 1
            }
        }
        return repeats
    }

    // MARK: - Dealing

    /// One picture per guesser: all different, nobody sees their own.
    ///
    /// A window onto the lineup, walked along by the caller word by word, so a
    /// small crowd of guessers still sees every artist's work over the round.
    private static func window(guessers: [String],
                               lineup: [String],
                               start: Int) -> [String] {
        let count = lineup.count
        for shift in 0..<count {
            let begin = ((start + shift) % count + count) % count
            let picked = (0..<guessers.count).map { lineup[(begin + $0) % count] }
            if zip(picked, guessers).allSatisfy({ $0 != $1 }) {
                return picked
            }
        }
        // Every window would show somebody their own picture; the round is one
        // player, and this is the solo case.
        return Array(lineup.prefix(guessers.count))
    }

    /// A random arrangement with no player looking at their own drawing.
    private static func derangement(of players: [String],
                                    using generator: inout SeededGenerator) -> [String] {
        for _ in 0..<64 {
            let shuffled = players.shuffled(using: &generator)
            if zip(shuffled, players).allSatisfy({ $0 != $1 }) {
                return shuffled
            }
        }

        // A rotation is always a derangement; use one if the random draws kept
        // finding fixed points, which with two players is what happens.
        let shift = Int.random(in: 1..<players.count, using: &generator)
        return Array(players[shift...]) + Array(players[..<shift])
    }

    /// Fifteen words in a random order.
    ///
    /// The last two drawings of the drawing phase are kept out of the first two
    /// guesses. They are the freshest in the room's memory, and the point of
    /// guessing is to have forgotten the word by the time the picture arrives.
    private static func order(using generator: inout SeededGenerator) -> [Int] {
        let count = DoodleRules.wordCount
        let freshest = Set([count - 2, count - 1])

        for _ in 0..<128 {
            var order = Array(0..<count)
            order.shuffle(using: &generator)
            if !freshest.contains(order[0]) && !freshest.contains(order[1]) {
                return order
            }
        }

        // The fallback only has to satisfy the rule; it does not have to be the
        // prettiest shuffle in the world.
        var fallback = Array(0..<count)
        fallback.shuffle(using: &generator)
        while freshest.contains(fallback[0]) || freshest.contains(fallback[1]) {
            fallback.append(fallback.removeFirst())
        }
        return fallback
    }
}
