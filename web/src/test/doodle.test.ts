import { describe, expect, it } from 'vitest';
import {
  ALLOWED_DRAW_SECONDS,
  ALL_WORDS,
  WORD_COUNT,
  draw,
  matches,
  momentAt,
} from '../games/doodle/words';
import { artistRepeats, makePlan, sequence } from '../games/doodle/plan';
import { standings, type DoodleGuess } from '../games/doodle/scoring';
import { SWIFT_DRAWS, SWIFT_PLAN } from '../games/doodle/parity.fixtures';

describe('the Doodle word bank and matching', () => {
  it('is the same 351-word bank as the app', () => {
    expect(ALL_WORDS).toHaveLength(351);
    expect(new Set(ALL_WORDS).size).toBe(351);
  });

  it('draws the same fifteen words as Swift from the same seed', () => {
    for (const seed of [1, 42, 1234]) {
      expect(draw(seed)).toEqual(SWIFT_DRAWS[seed as 1 | 42 | 1234]);
    }
  });

  it('accepts synonyms, plurals and ordinary misspellings', () => {
    expect(matches('bike', 'bicycle')).toBe(true);
    expect(matches('airplane', 'plane')).toBe(true);
    expect(matches('apples', 'apple')).toBe(true);
    expect(matches('giraf', 'giraffe')).toBe(true);
    expect(matches('bycicle', 'bicycle')).toBe(true);
    expect(matches('bicylce', 'bicycle')).toBe(true);
  });

  it('does not accept a category or another bank word', () => {
    expect(matches('fruit', 'apple')).toBe(false);
    expect(matches('house', 'horse')).toBe(false);
    expect(matches('train', 'rain')).toBe(false);
    expect(matches('car', 'cat')).toBe(false);
  });

  it('has the same clock boundaries as the app', () => {
    expect(momentAt(0, 4)).toEqual({ kind: 'drawing', word: 0, remaining: 4 });
    expect(momentAt(3.9, 4).kind).toBe('drawing');
    expect(momentAt(4, 4)).toEqual({ kind: 'pause', word: 0, nextIn: 1 });
    expect(momentAt(5, 4)).toEqual({ kind: 'drawing', word: 1, remaining: 4 });
    expect(momentAt(75, 4).kind).toBe('finished');
    expect(ALLOWED_DRAW_SECONDS).toEqual([3, 4, 5]);
  });
});

describe('the Doodle deal', () => {
  const players = ['aaaa1111', 'bbbb2222', 'cccc3333', 'dddd4444'];

  it('deals the same plan as Swift', () => {
    const plan = makePlan(99, players, draw(99));
    expect(plan).not.toBeNull();
    expect(plan!.order).toEqual(SWIFT_PLAN.order);
    expect(plan!.words).toEqual(SWIFT_PLAN.words);
    expect(plan!.players).toEqual(SWIFT_PLAN.players);
    expect(plan!.artists).toEqual(SWIFT_PLAN.artists);
  });

  it('gives every player every word once and never their own drawing', () => {
    const plan = makePlan(99, players, draw(99))!;
    for (const player of plan.players) {
      const seen = sequence(plan, player);
      expect(seen).toHaveLength(WORD_COUNT);
      expect(new Set(seen.map((item) => item.word)).size).toBe(WORD_COUNT);
      expect(seen.every((item) => item.artist !== player)).toBe(true);
    }
    expect(artistRepeats(plan)).toBeGreaterThanOrEqual(0);
  });

  it('keeps the last two drawings out of the first two guesses', () => {
    const plan = makePlan(99, players, draw(99))!;
    expect(plan.order[0]).toBeLessThan(WORD_COUNT - 2);
    expect(plan.order[1]).toBeLessThan(WORD_COUNT - 2);
  });

  it('lets a solo player draw for themselves', () => {
    const plan = makePlan(7, ['aaaa1111'], draw(7))!;
    expect(plan.players).toEqual(['aaaa1111']);
    expect(sequence(plan, 'aaaa1111').every((item) => item.artist === 'aaaa1111')).toBe(true);
  });
});

describe('the Doodle score', () => {
  const plan = makePlan(99, ['aaaa1111', 'bbbb2222', 'cccc3333', 'dddd4444'], draw(99))!;
  const names = {
    aaaa1111: 'A',
    bbbb2222: 'B',
    cccc3333: 'C',
    dddd4444: 'D',
  };

  it('gives the guesser one and the artist two', () => {
    const word = 0;
    const artist = plan.artists[word].aaaa1111;
    const guesses: Record<string, Record<number, DoodleGuess>> = {
      aaaa1111: {
        [word]: { text: plan.words[word], artist, createdAt: 1 },
      },
    };
    const rows = standings(plan, guesses, names, 'aaaa1111');
    expect(rows.find((row) => row.playerID === 'aaaa1111')?.guesses).toBe(1);
    expect(rows.find((row) => row.playerID === artist)?.artistPoints).toBe(2);
  });

  it('does not pay an artist for their own drawing', () => {
    const solo = makePlan(7, ['aaaa1111'], draw(7))!;
    const guesses = {
      aaaa1111: {
        0: { text: solo.words[0], artist: 'aaaa1111', createdAt: 1 },
      },
    };
    const rows = standings(solo, guesses, names, 'aaaa1111');
    expect(rows[0].total).toBe(1);
  });
});
