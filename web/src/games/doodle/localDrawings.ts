/**
 * The drawings this browser has made for a room, kept before the network is
 * asked for anything.
 *
 * The room's copy — `drawings/{shortId}/{word}` — is what everybody guesses
 * from, and it travels over the network, which is the part that fails: a locked
 * phone, a flaky connection, a tab that gets thrown out of memory. This is the
 * player's own copy, written the moment a word locks, so a picture somebody
 * just drew is not lost while the upload is still trying.
 *
 * One key per room, holding every round in it: a room is one evening and a
 * round is a seed, so the shape is small and clearing the room is one removal.
 *
 * `localStorage` rather than IndexedDB because the requirement is tiny and
 * urgent — fifteen small PNGs, written once each. If the quota refuses one, the
 * upload still has the picture in memory; this store is an improvement on that,
 * not a dependency.
 */

function key(gameId: string): string {
  return `vibe-doodle-drawings:${gameId}`;
}

/** A picture, and whether the room has acknowledged it. */
interface Recorded {
  data: string;
  sent: boolean;
}

/** Round seed → word index → the picture. */
type Rounds = Record<string, Record<string, Recorded>>;

function read(gameId: string): Rounds {
  try {
    const raw = localStorage.getItem(key(gameId));
    if (!raw) return {};
    const parsed: unknown = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object') return {};
    const rounds: Rounds = {};
    for (const [seed, drawings] of Object.entries(parsed as Record<string, unknown>)) {
      if (!drawings || typeof drawings !== 'object') continue;
      const words: Record<string, Recorded> = {};
      for (const [word, value] of Object.entries(drawings as Record<string, unknown>)) {
        const entry = value as Recorded | string;
        if (typeof entry === 'string' && entry) {
          // Written before the `sent` flag existed.
          words[word] = { data: entry, sent: false };
        } else if (entry && typeof entry === 'object'
          && typeof entry.data === 'string' && entry.data) {
          words[word] = { data: entry.data, sent: entry.sent === true };
        }
      }
      if (Object.keys(words).length > 0) rounds[seed] = words;
    }
    return rounds;
  } catch {
    return {};
  }
}

function write(gameId: string, rounds: Rounds): void {
  try {
    if (Object.keys(rounds).length === 0) localStorage.removeItem(key(gameId));
    else localStorage.setItem(key(gameId), JSON.stringify(rounds));
  } catch {
    // Full, or storage turned off. The upload still has the picture in memory.
  }
}

export function saveDrawing(gameId: string, seed: number, word: number, dataURL: string): void {
  const rounds = read(gameId);
  const round = rounds[String(seed)] ?? {};
  round[String(word)] = { data: dataURL, sent: false };
  rounds[String(seed)] = round;
  write(gameId, rounds);
}

/**
 * The room has the picture. It is kept until the room is left, because the
 * record of *which* words were drawn is what tells the browser it is finished
 * after a reload.
 */
export function markDrawingSent(gameId: string, seed: number, word: number): void {
  const rounds = read(gameId);
  const round = rounds[String(seed)];
  const entry = round?.[String(word)];
  if (!entry) return;
  entry.sent = true;
  write(gameId, rounds);
}

export function loadDrawing(gameId: string, seed: number, word: number): string | null {
  return read(gameId)[String(seed)]?.[String(word)]?.data ?? null;
}

/** The words drawn this round, sent or not. */
export function recordedWords(gameId: string, seed: number): number[] {
  return Object.keys(read(gameId)[String(seed)] ?? {})
    .map(Number)
    .filter(Number.isInteger);
}

/** Every picture still waiting to reach the room, for one round. */
export function pendingDrawings(gameId: string, seed: number): Record<number, string> {
  const pending: Record<number, string> = {};
  for (const [word, entry] of Object.entries(read(gameId)[String(seed)] ?? {})) {
    const index = Number(word);
    if (Number.isInteger(index) && !entry.sent) pending[index] = entry.data;
  }
  return pending;
}

export function removeDrawing(gameId: string, seed: number, word: number): void {
  const rounds = read(gameId);
  const round = rounds[String(seed)];
  if (!round) return;
  delete round[String(word)];
  if (Object.keys(round).length === 0) delete rounds[String(seed)];
  write(gameId, rounds);
}

/** The room is over for this player, this round and every round in it. */
export function clearDrawings(gameId: string): void {
  try {
    localStorage.removeItem(key(gameId));
  } catch {
    // Nothing to do; the pictures are the room's problem to prune.
  }
}
