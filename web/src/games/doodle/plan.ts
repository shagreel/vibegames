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
  /** The people guessing now. */
  players: string[];
}

/**
 * `roster` is everybody who was in the round when it started — the people whose
 * pictures exist, including anybody who has since left. `guessers` is who is
 * here to guess now. Keeping them apart lets a picture from somebody who went
 * to bed still be shown to the people who stayed.
 */
export function makePlan(
  seed: number,
  roster: string[],
  guessers: string[],
  words: string[],
): DoodlePlan | null {
  const sorted = [...new Set(guessers)].sort();
  const drawers = [...new Set([...roster, ...guessers])].sort();
  if (sorted.length === 0 || drawers.length === 0 || words.length < WORD_COUNT) return null;
  const roundWords = words.slice(0, WORD_COUNT);

  let best: DoodlePlan | null = null;
  let bestRepeats = Number.POSITIVE_INFINITY;

  for (let attempt = 0; attempt < 64; attempt += 1) {
    const generator = new SeededGenerator((seed + Math.imul(attempt, 7919)) >>> 0);
    const artists: Record<number, Record<string, string>> = {};
    // When somebody has left, the pictures are dealt from a fixed lineup and
    // the window walks along it, so no drawer's work falls off the end of the
    // round. When everybody is here the lineup is unused and the deal is the
    // same one it has always been.
    const everyoneHere = drawers.length === sorted.length;
    const lineup = everyoneHere ? drawers : [...drawers];
    if (!everyoneHere) shuffle(lineup, generator);
    for (let word = 0; word < WORD_COUNT; word += 1) {
      let dealt: string[];
      if (drawers.length === 1) {
        dealt = Array.from({ length: sorted.length }, () => drawers[0]);
      } else if (everyoneHere) {
        dealt = derangement(sorted, generator);
      } else {
        dealt = windowDeal(sorted, lineup, word * sorted.length);
      }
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

/** One picture per guesser: all different, nobody sees their own. */
function windowDeal(guessers: string[], lineup: string[], start: number): string[] {
  const count = lineup.length;
  for (let shift = 0; shift < count; shift += 1) {
    const begin = (((start + shift) % count) + count) % count;
    const picked = guessers.map((_, index) => lineup[(begin + index) % count]);
    if (picked.every((artist, index) => artist !== guessers[index])) return picked;
  }
  return lineup.slice(0, guessers.length);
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
