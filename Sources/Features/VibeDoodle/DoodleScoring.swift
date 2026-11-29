import Foundation

/// One line of the end-of-game ranking.
struct DoodleStanding: Identifiable, Equatable {
    let playerID: String
    let name: String
    let guesses: Int
    let artistPoints: Int
    let total: Int
    let rank: Int
    let isMe: Bool

    var id: String { playerID }
}

/// The scoring rules, away from the screen.
///
/// A correct guess is worth one point to the guesser and one to the player whose
/// drawing they understood. Every drawing is shown to exactly one person, so the
/// artist's point is never shared out by accident.
enum DoodleScoring {

    static func standings(plan: DoodlePlan,
                          guesses: [String: [Int: DoodleGuess]],
                          names: [String: String],
                          me: String?) -> [DoodleStanding] {
        var guessPoints: [String: Int] = [:]
        var artistPoints: [String: Int] = [:]

        for player in plan.players {
            guessPoints[player] = 0
            artistPoints[player] = 0
        }

        for (guesser, order) in plan.orders {
            for word in order {
                guard let guess = guesses[guesser]?[word],
                      DoodleWords.matches(guess.text, plan.words[word]) else { continue }
                // The artist stored with the guess is the person whose drawing
                // was actually put in front of this guesser. Fall back to the
                // planned deal only for an old/empty record.
                let artist = guess.artist.isEmpty
                    ? plan.artists[word]?[guesser]
                    : guess.artist
                guard let artist else { continue }
                guessPoints[guesser, default: 0] += 1
                // The drawing is the harder half: two points for the artist,
                // one for the guesser. Alone, the two roles are the same
                // person, so the picture is simply worth one.
                if artist != guesser {
                    artistPoints[artist, default: 0] += 2
                }
            }
        }

        let rows = plan.players.map { player in
            (player: player,
             guesses: guessPoints[player] ?? 0,
             artists: artistPoints[player] ?? 0)
        }
        .sorted { first, second in
            if first.guesses + first.artists != second.guesses + second.artists {
                return first.guesses + first.artists > second.guesses + second.artists
            }
            if first.guesses != second.guesses {
                return first.guesses > second.guesses
            }
            return (names[first.player] ?? first.player)
                .localizedCaseInsensitiveCompare(names[second.player] ?? second.player) == .orderedAscending
        }

        var result: [DoodleStanding] = []
        var currentRank = 0
        var previousTotal: Int?
        for (index, row) in rows.enumerated() {
            let total = row.guesses + row.artists
            if total != previousTotal {
                currentRank = index + 1
                previousTotal = total
            }
            result.append(DoodleStanding(
                playerID: row.player,
                name: names[row.player] ?? row.player,
                guesses: row.guesses,
                artistPoints: row.artists,
                total: total,
                rank: currentRank,
                isMe: row.player == me
            ))
        }
        return result
    }
}
