import { matches } from './words';
import type { DoodlePlan } from './plan';

export interface DoodleGuess {
  text: string;
  artist: string;
  createdAt: number;
}

export interface DoodleStanding {
  playerID: string;
  name: string;
  guesses: number;
  artistPoints: number;
  total: number;
  rank: number;
  isMe: boolean;
}

/** A correct guess is one for the guesser and two for the artist. */
export function standings(
  plan: DoodlePlan,
  guesses: Record<string, Record<number, DoodleGuess>>,
  names: Record<string, string>,
  me: string | null,
): DoodleStanding[] {
  const guessPoints: Record<string, number> = {};
  const artistPoints: Record<string, number> = {};
  for (const player of plan.players) {
    guessPoints[player] = 0;
    artistPoints[player] = 0;
  }

  for (const guesser of plan.players) {
    for (const word of plan.order) {
      const guess = guesses[guesser]?.[word];
      if (!guess || !matches(guess.text, plan.words[word])) continue;
      const artist = guess.artist || plan.artists[word]?.[guesser];
      if (!artist) continue;
      guessPoints[guesser] = (guessPoints[guesser] ?? 0) + 1;
      if (artist !== guesser) {
        artistPoints[artist] = (artistPoints[artist] ?? 0) + 2;
      }
    }
  }

  const rows = plan.players.map((player) => ({
    player,
    guesses: guessPoints[player] ?? 0,
    artists: artistPoints[player] ?? 0,
  })).sort((first, second) => {
    const firstTotal = first.guesses + first.artists;
    const secondTotal = second.guesses + second.artists;
    if (firstTotal !== secondTotal) return secondTotal - firstTotal;
    if (first.guesses !== second.guesses) return second.guesses - first.guesses;
    return (names[first.player] ?? first.player)
      .localeCompare(names[second.player] ?? second.player, undefined, { sensitivity: 'base' });
  });

  let currentRank = 0;
  let previousTotal: number | null = null;
  return rows.map((row, index) => {
    const total = row.guesses + row.artists;
    if (total !== previousTotal) {
      currentRank = index + 1;
      previousTotal = total;
    }
    return {
      playerID: row.player,
      name: names[row.player] ?? row.player,
      guesses: row.guesses,
      artistPoints: row.artists,
      total,
      rank: currentRank,
      isMe: row.player === me,
    };
  });
}
