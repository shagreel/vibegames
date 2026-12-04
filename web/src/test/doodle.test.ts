import { beforeEach, describe, expect, it } from 'vitest';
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
import { nameOf, snapshotFrom } from '../games/doodle/service';
import { base64Length, fitsRoom } from '../games/doodle/drawingSize';
import {
  clearDrawings,
  loadDrawing,
  markDrawingSent,
  pendingDrawings,
  recordedWords,
  removeDrawing,
  saveDrawing,
} from '../games/doodle/localDrawings';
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

  it('accepts how people actually say a long word', () => {
    // The note: "abbreviations should work as a valid guess."
    expect(matches('dino', 'dinosaur')).toBe(true);
    expect(matches('melon', 'watermelon')).toBe(true);
    expect(matches('heli', 'helicopter')).toBe(true);
    expect(matches('broc', 'broccoli')).toBe(true);
    expect(matches('skate', 'skateboard')).toBe(true);
  });

  it('does not accept a stub that could be anything', () => {
    expect(matches('din', 'dinosaur')).toBe(false);
    expect(matches('wat', 'watermelon')).toBe(false);
  });

  it('still refuses another word in the bank', () => {
    // "star" is a drawing of its own, so it cannot also be a starfish — that
    // rule comes before the abbreviation one.
    expect(matches('star', 'starfish')).toBe(false);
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
    const plan = makePlan(99, players, players, draw(99));
    expect(plan).not.toBeNull();
    expect(plan!.order).toEqual(SWIFT_PLAN.order);
    expect(plan!.words).toEqual(SWIFT_PLAN.words);
    expect(plan!.players).toEqual(SWIFT_PLAN.players);
    expect(plan!.artists).toEqual(SWIFT_PLAN.artists);
  });

  it('gives every player every word once and never their own drawing', () => {
    const plan = makePlan(99, players, players, draw(99))!;
    for (const player of plan.players) {
      const seen = sequence(plan, player);
      expect(seen).toHaveLength(WORD_COUNT);
      expect(new Set(seen.map((item) => item.word)).size).toBe(WORD_COUNT);
      expect(seen.every((item) => item.artist !== player)).toBe(true);
    }
    expect(artistRepeats(plan)).toBeGreaterThanOrEqual(0);
  });

  it('keeps the last two drawings out of the first two guesses', () => {
    const plan = makePlan(99, players, players, draw(99))!;
    expect(plan.order[0]).toBeLessThan(WORD_COUNT - 2);
    expect(plan.order[1]).toBeLessThan(WORD_COUNT - 2);
  });

  it('still shows the pictures of somebody who left', () => {
    const roster = ['aaaa1111', 'bbbb2222', 'cccc3333', 'dddd4444'];
    const guessers = ['aaaa1111', 'bbbb2222', 'cccc3333'];
    const plan = makePlan(99, roster, guessers, draw(99))!;

    expect(plan.players).toEqual(guessers);
    const seen = new Set<string>();
    for (const word of plan.order) {
      const artists = Object.values(plan.artists[word]);
      expect(new Set(artists).size).toBe(artists.length);
      for (const [guesser, artist] of Object.entries(plan.artists[word])) {
        expect(artist).not.toBe(guesser);
        seen.add(artist);
      }
    }
    // The player who left drew pictures; they should still be seen.
    expect(seen.has('dddd4444')).toBe(true);
  });

  it('lets a solo player draw for themselves', () => {
    const plan = makePlan(7, ['aaaa1111'], ['aaaa1111'], draw(7))!;
    expect(plan.players).toEqual(['aaaa1111']);
    expect(sequence(plan, 'aaaa1111').every((item) => item.artist === 'aaaa1111')).toBe(true);
  });
});

describe('the Doodle score', () => {
  const plan = makePlan(99, ['aaaa1111', 'bbbb2222', 'cccc3333', 'dddd4444'], ['aaaa1111', 'bbbb2222', 'cccc3333', 'dddd4444'], draw(99))!;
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
    const solo = makePlan(7, ['aaaa1111'], ['aaaa1111'], draw(7))!;
    const guesses = {
      aaaa1111: {
        0: { text: solo.words[0], artist: 'aaaa1111', createdAt: 1 },
      },
    };
    const rows = standings(solo, guesses, names, 'aaaa1111');
    expect(rows[0].total).toBe(1);
  });
});

/**
 * A room forgets who is present — a closed tab, a locked phone, somebody going
 * to bed — and the note that came back from a real game was that the results
 * then called that person "a1b2c3d4". Presence and identity are two different
 * things, so the name outlives the roster entry.
 */
describe('the Doodle names', () => {
  it('keeps the name after the player has left', () => {
    const snapshot = snapshotFrom(
      { seed: 1, phase: 'guessing' },
      {},
      { aaaa1111: 'Alex', bbbb2222: 'Sam' },
      null,
      null,
    );

    expect(snapshot.players).toEqual({});
    expect(nameOf(snapshot, 'aaaa1111')).toBe('Alex');
    expect(nameOf(snapshot, 'bbbb2222')).toBe('Sam');
  });

  it('prefers the roster when a player is still here', () => {
    const snapshot = snapshotFrom(
      { seed: 1 },
      { aaaa1111: { name: 'Alexandra' } },
      { aaaa1111: 'Alex' },
      null,
      null,
    );

    expect(nameOf(snapshot, 'aaaa1111')).toBe('Alexandra');
  });

  it('still has something to call a player nobody has a name for', () => {
    const snapshot = snapshotFrom({ seed: 1 }, null, null, null, null);
    expect(nameOf(snapshot, 'cccc3333')).toBe('cccc3333');
  });
});

/**
 * The browser's own copy of the pictures, which is what makes "finished" a
 * local fact: the room is told the player is done as soon as the words are
 * drawn, and the uploads catch up from here.
 */
describe('the Doodle pictures kept on the device', () => {
  beforeEach(() => localStorage.clear());

  it('keeps a picture until it reaches the room', () => {
    saveDrawing('tram-puff', 99, 3, 'data:image/png;base64,AAAA');

    expect(loadDrawing('tram-puff', 99, 3)).toBe('data:image/png;base64,AAAA');
    expect(pendingDrawings('tram-puff', 99)).toEqual({ 3: 'data:image/png;base64,AAAA' });

    removeDrawing('tram-puff', 99, 3);
    expect(pendingDrawings('tram-puff', 99)).toEqual({});
  });

  it('remembers what it drew even after the room has the picture', () => {
    saveDrawing('tram-puff', 99, 3, 'data:image/png;base64,AAAA');
    markDrawingSent('tram-puff', 99, 3);

    // Nothing left to send...
    expect(pendingDrawings('tram-puff', 99)).toEqual({});
    // ...but the word still counts as drawn, which is what tells a reloaded
    // tab that it is finished.
    expect(recordedWords('tram-puff', 99)).toEqual([3]);
  });

  it('does not mix up two rounds in the same room', () => {
    saveDrawing('tram-puff', 1, 0, 'round-one');
    saveDrawing('tram-puff', 2, 0, 'round-two');

    expect(pendingDrawings('tram-puff', 1)).toEqual({ 0: 'round-one' });
    expect(pendingDrawings('tram-puff', 2)).toEqual({ 0: 'round-two' });
  });

  it('forgets the room when the player leaves it', () => {
    saveDrawing('tram-puff', 1, 0, 'one');
    saveDrawing('tram-puff', 2, 0, 'two');
    saveDrawing('other-room', 1, 0, 'elsewhere');

    clearDrawings('tram-puff');

    expect(pendingDrawings('tram-puff', 1)).toEqual({});
    expect(pendingDrawings('tram-puff', 2)).toEqual({});
    // Another room is not this one.
    expect(pendingDrawings('other-room', 1)).toEqual({ 0: 'elsewhere' });
  });

  it('is not fooled by junk under the key', () => {
    localStorage.setItem('vibe-doodle-drawings:tram-puff:1', 'not json');
    expect(pendingDrawings('tram-puff', 1)).toEqual({});

    localStorage.setItem('vibe-doodle-drawings:tram-puff:2', '{"0": 42}');
    expect(pendingDrawings('tram-puff', 2)).toEqual({});
  });
});

/**
 * The room refuses a picture over its size limit, and no retry can fix a size.
 * The upload shrinks rather than throws, which starts with knowing whether it
 * has to.
 */
describe('the Doodle drawing size', () => {
  const png = (bytes: number) => `data:image/png;base64,${'A'.repeat(bytes)}`;

  it('measures the picture rather than the prefix', () => {
    expect(base64Length(png(10))).toBe(10);
  });

  it('knows when the room will refuse it', () => {
    expect(fitsRoom(png(100))).toBe(true);
    expect(fitsRoom(png(500_000))).toBe(false);
  });

  it('treats the limit as exclusive above, not below', () => {
    expect(fitsRoom(png(460_000))).toBe(true);
    expect(fitsRoom(png(460_001))).toBe(false);
  });
});
