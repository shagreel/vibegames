import { SeededGenerator, shuffle } from '../../lib/seeded';
import { WORD_COUNT } from './words';

/**
 * Who sees whose drawing, and in what order.
 *
 * This is a direct port of `DoodlePlan.swift`: one seed and the sorted player
 * list are enough for every phone and every browser to deal the same pictures.
 * The plan is never stored.
 */
export interface DoodlePlan {
  order: number[];
  artists: Record<number, Record<string, string>>;
  words: string[];
  players: string[];
}

export function makePlan(seed: number, players: string[], words: string[]): DoodlePlan | null {
  const sorted = [...new Set(players)].sort();
  if (sorted.length === 0 || words.length < WORD_COUNT) return null;
  const roundWords = words.slice(0, WORD_COUNT);

  let best: DoodlePlan | null = null;
  let bestRepeats = Number.POSITIVE_INFINITY;

  for (let attempt = 0; attempt < 64; attempt += 1) {
    const generator = new SeededGenerator((seed + Math.imul(attempt, 7919)) >>> 0);
    const artists: Record<number, Record<string, string>> = {};
    for (let word = 0; word < WORD_COUNT; word += 1) {
      const dealt = sorted.length === 1 ? sorted : derangement(sorted, generator);
      const byGuesser: Record<string, string> = {};
      sorted.forEach((guesser, index) => { byGuesser[guesser] = dealt[index]; });
      artists[word] = byGuesser;
    }

    const candidate: DoodlePlan = { order: planOrder(generator), artists, words: roundWords, players: sorted };
    const repeats = artistRepeats(candidate);
    if (repeats < bestRepeats) {
      bestRepeats = repeats;
      best = candidate;
    }
    if (repeats === 0) break;
  }
  return best;
}

export function sequence(plan: DoodlePlan, player: string): { word: number; artist: string }[] {
  return plan.order.flatMap((word) => {
    const artist = plan.artists[word]?.[player];
    return artist ? [{ word, artist }] : [];
  });
}

export function artistRepeats(plan: DoodlePlan): number {
  let repeats = 0;
  for (const player of plan.players) {
    const artists = sequence(plan, player).map((item) => item.artist);
    for (let index = 1; index < artists.length; index += 1) {
      if (artists[index] === artists[index - 1]) repeats += 1;
    }
  }
  return repeats;
}

function derangement(players: string[], generator: SeededGenerator): string[] {
  for (let attempt = 0; attempt < 64; attempt += 1) {
    const shuffled = [...players];
    shuffle(shuffled, generator);
    if (shuffled.every((player, index) => player !== players[index])) return shuffled;
  }
  const shift = 1 + generator.nextBounded(players.length - 1);
  return [...players.slice(shift), ...players.slice(0, shift)];
}

/** Fifteen words in a random order, with the freshest two not first. */
function planOrder(generator: SeededGenerator): number[] {
  const freshest = new Set([WORD_COUNT - 2, WORD_COUNT - 1]);
  for (let attempt = 0; attempt < 128; attempt += 1) {
    const order = Array.from({ length: WORD_COUNT }, (_, index) => index);
    shuffle(order, generator);
    if (!freshest.has(order[0]) && !freshest.has(order[1])) return order;
  }
  const fallback = Array.from({ length: WORD_COUNT }, (_, index) => index);
  shuffle(fallback, generator);
  while (freshest.has(fallback[0]) || freshest.has(fallback[1])) {
    fallback.push(fallback.shift() as number);
  }
  return fallback;
}
