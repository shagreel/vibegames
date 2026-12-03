import { SeededGenerator, shuffle } from '../../lib/seeded';
import { DOODLE_WORDS } from './words.generated';

/** Fifteen words, in the order everybody draws them. */
export const WORD_COUNT = 15;
export const DEFAULT_DRAW_SECONDS = 4;
export const ALLOWED_DRAW_SECONDS = [3, 4, 5] as const;
export const PAUSE_SECONDS = 1;

export const ALL_WORDS: readonly string[] = [...DOODLE_WORDS];

/** One seed, one order: every device in the room must draw the same words. */
export function draw(seed: number, count = WORD_COUNT): string[] {
  if (count <= 0) return [];
  const generator = new SeededGenerator(seed);
  const pool = [...ALL_WORDS];
  shuffle(pool, generator);
  return pool.slice(0, Math.min(count, pool.length));
}

/** A fresh seed whose words have not been drawn recently. */
export function seedAvoiding(recent: readonly string[]): number {
  const blocked = new Set(recent);
  if (blocked.size === 0) return randomSeed();

  let bestSeed = randomSeed();
  let fewestRepeats = Number.POSITIVE_INFINITY;
  for (let attempt = 0; attempt < 256; attempt += 1) {
    const candidate = randomSeed();
    const repeats = draw(candidate).filter((word) => blocked.has(word)).length;
    if (repeats === 0) return candidate;
    if (repeats < fewestRepeats) {
      fewestRepeats = repeats;
      bestSeed = candidate;
    }
  }
  return bestSeed;
}

export function randomSeed(): number {
  const values = new Uint32Array(1);
  crypto.getRandomValues(values);
  return values[0];
}

/** What a typed guess is compared as. */
export function normalise(text: string): string {
  return Array.from(text.toLowerCase())
    .filter((character) => /[\p{L}\p{N}]/u.test(character))
    .join('');
}

const aliases: Record<string, string[]> = {
  bicycle: ['bike', 'cycle'],
  plane: ['airplane', 'aeroplane', 'aircraft'],
  boat: ['ship'],
  car: ['automobile'],
  phone: ['telephone', 'mobile phone', 'cellphone'],
  glasses: ['spectacles', 'eyeglasses'],
  gift: ['present'],
  house: ['home'],
  'teddy bear': ['teddy'],
  'magnifying glass': ['magnifier'],

  // Short forms: the note was "abbreviations should work as a valid guess".
  dinosaur: ['dino'],
  helicopter: ['heli', 'chopper'],
  submarine: ['sub'],
  skateboard: ['skate', 'board'],
  telescope: ['scope'],
  lollipop: ['lolly'],
  watermelon: ['melon'],
  strawberry: ['berry'],
  broccoli: ['broc'],
  headphones: ['headphone', 'earphones'],
  snowflake: ['flake'],
  mushroom: ['shroom'],
  jellyfish: ['jelly'],
  windmill: ['mill'],
  campfire: ['camp'],
  'hot air balloon': ['blimp'],
};

function pluralForms(word: string): string[] {
  if (!word) return [];
  const forms = new Set<string>([`${word}s`]);
  if (word.endsWith('s') || word.endsWith('x') || word.endsWith('ch') || word.endsWith('sh')) {
    forms.add(`${word}es`);
  }
  if (word.endsWith('y') && word.length > 1) {
    const vowels = new Set(['a', 'e', 'i', 'o', 'u']);
    const before = word[word.length - 2];
    if (!vowels.has(before)) forms.add(`${word.slice(0, -1)}ies`);
  }
  return [...forms];
}

const normalisedBank = new Set(ALL_WORDS.map(normalise));

const knownAnswers = (() => {
  const known = new Set(normalisedBank);
  for (const word of ALL_WORDS) {
    pluralForms(normalise(word)).forEach((form) => known.add(form));
  }
  for (const [word, values] of Object.entries(aliases)) {
    known.add(normalise(word));
    for (const value of values) {
      known.add(normalise(value));
      pluralForms(normalise(value)).forEach((form) => known.add(form));
    }
  }
  return known;
})();

export function acceptedAnswers(answer: string): Set<string> {
  const accepted = new Set<string>([normalise(answer)]);
  for (const alias of aliases[answer] ?? []) accepted.add(normalise(alias));
  for (const value of [...accepted]) {
    pluralForms(value).forEach((form) => accepted.add(form));
  }
  return accepted;
}

export function matches(guess: string, answer: string): boolean {
  const typed = normalise(guess);
  if (!typed) return false;

  const accepted = acceptedAnswers(answer);
  if (accepted.has(typed)) return true;
  if (knownAnswers.has(typed)) return false;

  // An abbreviation: the start of a long word, which is how people say them
  // ("dino", "broc"). Four letters is enough to mean something; a guess that is
  // another word in the bank was refused just above.
  if (typed.length >= 4
    && Array.from(accepted).some((candidate) => candidate.length >= 6 && candidate.startsWith(typed))) {
    return true;
  }
  if (typed.length < 5) return false;

  for (const candidate of accepted) {
    if (!candidate || typed[0] !== candidate[0]) continue;
    const longest = Math.max(typed.length, candidate.length);
    const limit = longest >= 7 ? 2 : 1;
    if (Math.abs(typed.length - candidate.length) > limit) continue;
    if (editDistance(typed, candidate) <= limit) return true;
  }
  return false;
}

/** Damerau-Levenshtein, so a swapped pair is one mistake. */
function editDistance(first: string, second: string): number {
  const a = Array.from(first);
  const b = Array.from(second);
  const distance: number[][] = Array.from({ length: a.length + 1 }, () =>
    Array.from({ length: b.length + 1 }, () => 0),
  );
  for (let i = 0; i <= a.length; i += 1) distance[i][0] = i;
  for (let j = 0; j <= b.length; j += 1) distance[0][j] = j;

  for (let i = 1; i <= a.length; i += 1) {
    for (let j = 1; j <= b.length; j += 1) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      distance[i][j] = Math.min(
        distance[i - 1][j] + 1,
        distance[i][j - 1] + 1,
        distance[i - 1][j - 1] + cost,
      );
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) {
        distance[i][j] = Math.min(distance[i][j], distance[i - 2][j - 2] + 1);
      }
    }
  }
  return distance[a.length][b.length];
}

export type DoodleMoment =
  | { kind: 'before' }
  | { kind: 'drawing'; word: number; remaining: number }
  | { kind: 'pause'; word: number; nextIn: number }
  | { kind: 'finished' };

export function sanitisedDrawSeconds(seconds: number): number {
  return (ALLOWED_DRAW_SECONDS as readonly number[]).includes(seconds)
    ? seconds
    : DEFAULT_DRAW_SECONDS;
}

export function cycleSeconds(seconds: number): number {
  return sanitisedDrawSeconds(seconds) + PAUSE_SECONDS;
}

export function totalSeconds(seconds: number): number {
  return cycleSeconds(seconds) * WORD_COUNT;
}

export function momentAt(elapsed: number, drawSeconds = DEFAULT_DRAW_SECONDS): DoodleMoment {
  const seconds = sanitisedDrawSeconds(drawSeconds);
  const cycle = cycleSeconds(seconds);
  if (elapsed < 0) return { kind: 'before' };
  if (elapsed >= totalSeconds(seconds)) return { kind: 'finished' };

  const word = Math.min(WORD_COUNT - 1, Math.floor(elapsed / cycle));
  const within = elapsed - word * cycle;
  if (within < seconds) return { kind: 'drawing', word, remaining: seconds - within };
  return { kind: 'pause', word, nextIn: cycle - within };
}
