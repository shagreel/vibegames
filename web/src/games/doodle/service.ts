import {
  get,
  onDisconnect,
  onValue,
  ref,
  remove,
  serverTimestamp,
  set,
  update,
  type Unsubscribe,
} from 'firebase/database';
import { database } from '../../firebase';
import { shortId } from '../../lib/shortId';
import { DEFAULT_DRAW_SECONDS, sanitisedDrawSeconds } from './words';
import type { DoodleGuess } from './scoring';

/**
 * A shared Vibe Doodle room.
 *
 *   doodle/{gameId}
 *     meta/                  seed, creator, host, createdAt, phase,
 *                            drawStartedAt, guessStartedAt, guessers, drawSeconds
 *     players/{shortId}      { name, joinedAt }
 *     drawings/{shortId}/{word}  { data, width, height, updatedAt }
 *     guesses/{shortId}/{word}   { text, artist, createdAt }
 *     done/drawing/{shortId}     true
 *     done/guessing/{shortId}    true
 *
 * The word order and who sees whose picture are derived from the seed, so only
 * the pictures and guesses travel. New drawings are PNG, recognised by the
 * base64 signature; old records are PencilKit and remain readable by iOS.
 */
export type DoodlePhase = 'lobby' | 'drawing' | 'guessing';

export interface DoodleDrawing {
  data: string;
  width: number;
  height: number;
  format: 'png' | 'pk';
}

export interface DoodleSnapshot {
  exists: boolean;
  seed: number | null;
  creator: string | null;
  host: string | null;
  phase: DoodlePhase;
  drawSeconds: number;
  drawStartedAt: number | null;
  guessStartedAt: number | null;
  guessers: string[];
  /** Everybody who was in the round when it started, from `meta.roster`. */
  roster: string[];
  players: Record<string, string>;
  /** Names that outlive presence, so a room never shows a short id instead. */
  names: Record<string, string>;
  drawingDone: Set<string>;
  guessingDone: Set<string>;
  guesses: Record<string, Record<number, DoodleGuess>>;
}

/** What to call a player, present or not. */
export function nameOf(snapshot: DoodleSnapshot, id: string): string {
  return snapshot.players[id] ?? snapshot.names[id] ?? id;
}

export const EMPTY_SNAPSHOT: DoodleSnapshot = {
  exists: false,
  seed: null,
  creator: null,
  host: null,
  phase: 'lobby',
  drawSeconds: DEFAULT_DRAW_SECONDS,
  drawStartedAt: null,
  guessStartedAt: null,
  guessers: [],
  roster: [],
  players: {},
  names: {},
  drawingDone: new Set(),
  guessingDone: new Set(),
  guesses: {},
};

function object(value: unknown): Record<string, unknown> {
  return value && typeof value === 'object' ? value as Record<string, unknown> : {};
}

function millis(value: unknown): number | null {
  return typeof value === 'number' && value > 0 ? value : null;
}

function doneSet(value: unknown): Set<string> {
  const result = new Set<string>();
  for (const [key, entry] of Object.entries(object(value))) {
    if (entry === true) result.add(key);
  }
  return result;
}

function guessesFrom(raw: unknown): Record<string, Record<number, DoodleGuess>> {
  const result: Record<string, Record<number, DoodleGuess>> = {};
  for (const [guesser, value] of Object.entries(object(raw))) {
    const byWord: Record<number, DoodleGuess> = {};
    for (const [word, entry] of Object.entries(object(value))) {
      const index = Number(word);
      const record = object(entry);
      if (!Number.isInteger(index) || typeof record.text !== 'string' || typeof record.artist !== 'string') continue;
      byWord[index] = {
        text: record.text,
        artist: record.artist,
        createdAt: typeof record.createdAt === 'number' ? record.createdAt : 0,
      };
    }
    result[guesser] = byWord;
  }
  return result;
}

export function snapshotFrom(metaRaw: unknown, playersRaw: unknown, namesRaw: unknown, doneRaw: unknown, guessesRaw: unknown): DoodleSnapshot {
  const meta = object(metaRaw);
  const players: Record<string, string> = {};
  for (const [id, entry] of Object.entries(object(playersRaw))) {
    const name = object(entry).name;
    if (typeof name === 'string') players[id] = name;
  }
  const names: Record<string, string> = {};
  for (const [id, value] of Object.entries(object(namesRaw))) {
    if (typeof value === 'string' && value) names[id] = value;
  }
  const done = object(doneRaw);
  const phase = meta.phase === 'drawing' || meta.phase === 'guessing' ? meta.phase : 'lobby';
  const seed = typeof meta.seed === 'number' ? meta.seed >>> 0 : null;
  return {
    exists: Object.keys(meta).length > 0,
    seed,
    creator: typeof meta.creator === 'string' ? meta.creator : null,
    host: typeof meta.host === 'string' ? meta.host : null,
    phase,
    drawSeconds: sanitisedDrawSeconds(typeof meta.drawSeconds === 'number' ? Math.trunc(meta.drawSeconds) : DEFAULT_DRAW_SECONDS),
    drawStartedAt: millis(meta.drawStartedAt),
    guessStartedAt: millis(meta.guessStartedAt),
    guessers: typeof meta.guessers === 'string' && meta.guessers
      ? meta.guessers.split(',').filter(Boolean)
      : [],
    roster: typeof meta.roster === 'string' && meta.roster
      ? meta.roster.split(',').filter(Boolean)
      : [],
    players,
    names,
    drawingDone: doneSet(done.drawing),
    guessingDone: doneSet(done.guessing),
    guesses: guessesFrom(guessesRaw),
  };
}

function isPNG(base64: string): boolean {
  return base64.startsWith('iVBORw0KGgo');
}

export function observeGame(gameId: string, onChange: (snapshot: DoodleSnapshot) => void): () => void {
  let meta: unknown = null;
  let players: unknown = null;
  let names: unknown = null;
  let done: unknown = null;
  let guesses: unknown = null;
  const unsubscribers: Unsubscribe[] = [];
  const emit = () => onChange(snapshotFrom(meta, players, names, done, guesses));

  unsubscribers.push(onValue(ref(database, `doodle/${gameId}/meta`), (snap) => { meta = snap.val(); emit(); }));
  unsubscribers.push(onValue(ref(database, `doodle/${gameId}/players`), (snap) => { players = snap.val(); emit(); }));
  unsubscribers.push(onValue(ref(database, `doodle/${gameId}/names`), (snap) => { names = snap.val(); emit(); }));
  unsubscribers.push(onValue(ref(database, `doodle/${gameId}/done`), (snap) => { done = snap.val(); emit(); }));
  unsubscribers.push(onValue(ref(database, `doodle/${gameId}/guesses`), (snap) => { guesses = snap.val(); emit(); }));
  return () => unsubscribers.forEach((unsubscribe) => unsubscribe());
}

export function observeServerOffset(onChange: (seconds: number) => void): () => void {
  return onValue(ref(database, '.info/serverTimeOffset'), (snap) => {
    const milliseconds = typeof snap.val() === 'number' ? snap.val() : 0;
    onChange(milliseconds / 1000);
  });
}

function playerRef(gameId: string, playerId: string) {
  return ref(database, `doodle/${gameId}/players/${shortId(playerId, gameId)}`);
}

function registerPresence(gameId: string, playerId: string): void {
  onDisconnect(playerRef(gameId, playerId)).remove();
}

/** Puts this player back after a reconnect without reopening the lobby. */
export async function ensurePresent(gameId: string, playerId: string, name: string): Promise<void> {
  const target = playerRef(gameId, playerId);
  const current = await get(target);
  if (!current.exists()) {
    await set(target, { name, joinedAt: Date.now() });
  }
  // Presence leaves; the name stays, so the results do not turn a person into
  // a short id when they close the tab.
  await set(ref(database, `doodle/${gameId}/names/${shortId(playerId, gameId)}`), name).catch(() => undefined);
  registerPresence(gameId, playerId);
}

/**
 * Re-adds the player whenever the socket comes back. A phone that locks its
 * screen drops the connection, and `onDisconnect` removes the roster entry; the
 * drawings and the done flag remain, so without this the room says zero players
 * and waits forever.
 */
export function observePresence(gameId: string, playerId: string, name: string): () => void {
  void ensurePresent(gameId, playerId, name).catch(() => undefined);
  return onValue(ref(database, '.info/connected'), (snap) => {
    if (snap.val() === true) {
      void ensurePresent(gameId, playerId, name).catch(() => undefined);
    }
  });
}

async function hasProgress(gameId: string, playerId: string): Promise<boolean> {
  const short = shortId(playerId, gameId);
  const checks = await Promise.all([
    get(ref(database, `doodle/${gameId}/drawings/${short}`)),
    get(ref(database, `doodle/${gameId}/done/drawing/${short}`)),
    get(ref(database, `doodle/${gameId}/done/guessing/${short}`)),
    get(ref(database, `doodle/${gameId}/guesses/${short}`)),
  ]);
  return checks.some((snapshot) => snapshot.exists());
}

/**
 * Writes a name the room is missing, for a player who is in it.
 *
 * Anybody can do this from what `players` already says, which heals a room
 * whose players joined before their client wrote `names`, or a tab that has
 * been open since before that existed.
 */
export async function rememberName(gameId: string, playerId: string, name: string): Promise<void> {
  await set(ref(database, `doodle/${gameId}/names/${shortId(playerId, gameId)}`), name);
}

export function removePresence(gameId: string, playerId: string): void {
  void remove(playerRef(gameId, playerId)).catch(() => undefined);
}

export async function createGame(
  gameId: string,
  seed: number,
  creatorName: string,
  playerId: string,
  drawSeconds = DEFAULT_DRAW_SECONDS,
): Promise<void> {
  const short = shortId(playerId, gameId);
  await set(ref(database, `doodle/${gameId}`), {
    meta: {
      seed: seed >>> 0,
      creator: creatorName,
      host: short,
      createdAt: Date.now(),
      phase: 'lobby',
      drawSeconds: sanitisedDrawSeconds(drawSeconds),
    },
    players: {
      [short]: { name: creatorName, joinedAt: Date.now() },
    },
  });
  registerPresence(gameId, playerId);
}

export async function joinGame(gameId: string, playerId: string, name: string): Promise<void> {
  const meta = await get(ref(database, `doodle/${gameId}/meta`));
  if (!meta.exists()) throw new Error('No game with that code');
  const phase = meta.val()?.phase;
  if (phase && phase !== 'lobby') {
    // A reconnect is not a new player. Their own drawing or completion is the
    // proof, so the same person can come back into a round already under way.
    if (!(await hasProgress(gameId, playerId))) {
      throw new Error('That game has already started');
    }
  }
  await set(playerRef(gameId, playerId), { name, joinedAt: Date.now() });
  registerPresence(gameId, playerId);
}

export async function setDrawSeconds(gameId: string, seconds: number): Promise<void> {
  await set(ref(database, `doodle/${gameId}/meta/drawSeconds`), sanitisedDrawSeconds(seconds));
}

export async function startDrawing(gameId: string, roster: string[]): Promise<void> {
  await update(ref(database, `doodle/${gameId}/meta`), {
    phase: 'drawing',
    drawStartedAt: serverTimestamp(),
    // The cast, written down once: everybody here is part of the round from
    // now on, even if they close the tab before it ends.
    roster: [...roster].sort().join(','),
  });
}

export async function startGuessing(gameId: string, guessers: string[]): Promise<void> {
  await update(ref(database, `doodle/${gameId}/meta`), {
    phase: 'guessing',
    guessStartedAt: serverTimestamp(),
    guessers: [...guessers].sort().join(','),
  });
}

export async function uploadDrawing(
  gameId: string,
  playerId: string,
  wordIndex: number,
  dataURL: string,
  width: number,
  height: number,
): Promise<void> {
  const encoded = dataURL.replace(/^data:image\/png;base64,/, '');
  if (encoded.length > 500_000) throw new Error('That drawing is too large');
  // No `format` field: the live rules predate web Doodle. A PNG base64 always
  // starts with the signature below, and the old PencilKit records do not.
  await set(ref(database, `doodle/${gameId}/drawings/${shortId(playerId, gameId)}/${wordIndex}`), {
    data: encoded,
    width,
    height,
    updatedAt: Date.now(),
  });
}

export async function markDrawingDone(gameId: string, playerId: string): Promise<void> {
  await set(ref(database, `doodle/${gameId}/done/drawing/${shortId(playerId, gameId)}`), true);
}

/** The room has no picture at that path, and the round should skip it. */
export class MissingDrawing extends Error {}

/** The words this player has already put in the room. */
export async function drawnWords(gameId: string, playerId: string): Promise<Set<number>> {
  const snap = await get(ref(database, `doodle/${gameId}/drawings/${shortId(playerId, gameId)}`));
  const words = new Set<number>();
  for (const word of Object.keys(object(snap.val()))) {
    const index = Number(word);
    if (Number.isInteger(index)) words.add(index);
  }
  return words;
}

export async function fetchDrawing(gameId: string, artist: string, wordIndex: number): Promise<DoodleDrawing> {
  const snap = await get(ref(database, `doodle/${gameId}/drawings/${artist}/${wordIndex}`));
  if (!snap.exists()) throw new MissingDrawing('That drawing is missing');
  const value = object(snap.val());
  if (typeof value.data !== 'string') throw new MissingDrawing('That drawing is missing');
  return {
    data: value.data,
    width: typeof value.width === 'number' ? value.width : 620,
    height: typeof value.height === 'number' ? value.height : 620,
    format: isPNG(value.data) ? 'png' : 'pk',
  };
}

export async function fetchAllDrawings(gameId: string): Promise<Record<string, Record<number, DoodleDrawing>>> {
  const snap = await get(ref(database, `doodle/${gameId}/drawings`));
  const result: Record<string, Record<number, DoodleDrawing>> = {};
  for (const [artist, value] of Object.entries(object(snap.val()))) {
    const byWord: Record<number, DoodleDrawing> = {};
    for (const [word, entry] of Object.entries(object(value))) {
      const index = Number(word);
      const record = object(entry);
      if (!Number.isInteger(index) || typeof record.data !== 'string') continue;
      byWord[index] = {
        data: record.data,
        width: typeof record.width === 'number' ? record.width : 620,
        height: typeof record.height === 'number' ? record.height : 620,
        format: isPNG(record.data) ? 'png' : 'pk',
      };
    }
    result[artist] = byWord;
  }
  return result;
}

export async function submitGuess(
  gameId: string,
  playerId: string,
  wordIndex: number,
  text: string,
  artist: string,
): Promise<void> {
  await set(ref(database, `doodle/${gameId}/guesses/${shortId(playerId, gameId)}/${wordIndex}`), {
    text,
    artist,
    createdAt: Date.now(),
  });
}

export async function markGuessingDone(gameId: string, playerId: string): Promise<void> {
  await set(ref(database, `doodle/${gameId}/done/guessing/${shortId(playerId, gameId)}`), true);
}

export async function playAgain(gameId: string, seed: number): Promise<void> {
  await update(ref(database, `doodle/${gameId}/meta`), {
    seed: seed >>> 0,
    phase: 'lobby',
    drawStartedAt: 0,
    guessStartedAt: 0,
    guessers: '',
  });
  await remove(ref(database, `doodle/${gameId}/drawings`));
  await remove(ref(database, `doodle/${gameId}/guesses`));
  await remove(ref(database, `doodle/${gameId}/done`));
}

export { shortId };
