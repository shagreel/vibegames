import {
  forwardRef,
  useEffect,
  useImperativeHandle,
  useMemo,
  useRef,
  useState,
} from 'react';
import { GameHeader } from '../../hub/GameHeader';
import { GameCodeBadge } from '../../hub/GameCodeBadge';
import { GameMessage } from '../../hub/GameMessage';
import { Lobby as SharedLobby, LobbyCard } from '../../hub/Lobby';
import { RoundOver } from '../../hub/RoundOver';
import { SupportButton } from '../../hub/Support';
import HowToPlay, { type HowToPlayContent } from '../../hub/HowToPlay';
import { GAMES, trackGameFinish, trackGameStart } from '../../analytics';
import { MAX_NAME_LENGTH, hostedGame, isHosting, playerId, playerName, setPlayerName } from '../../identity';
import { makeGameCode, normaliseGameCode } from '../../lib/gameCode';
import {
  ALLOWED_DRAW_SECONDS,
  WORD_COUNT,
  draw,
  matches,
  momentAt,
  seedAvoiding,
  type DoodleMoment,
} from './words';
import { fitDrawing } from './drawingSize';
import { makePlan, sequence, type DoodlePlan } from './plan';
import { cycleSeconds } from './words';
import {
  clearDrawings,
  markDrawingSent,
  pendingDrawings,
  recordedWords,
  saveDrawing,
} from './localDrawings';
import { standings, type DoodleStanding } from './scoring';
import {
  EMPTY_SNAPSHOT,
  createGame,
  fetchAllDrawings,
  drawnWords,
  fetchDrawing,
  MissingDrawing,
  joinGame,
  markDrawingDone,
  markGuessingDone,
  observeGame,
  observePresence,
  observeServerOffset,
  playAgain,
  removePresence,
  setDrawSeconds,
  shortId as shortIdForGame,
  startDrawing,
  startGuessing,
  nameOf,
  rememberName,
  submitGuess,
  uploadDrawing,
  type DoodleSnapshot,
} from './service';
import './VibeDoodle.css';

const RECENT_KEY = 'vibedoodle.recentWords';
const RECENT_LIMIT = WORD_COUNT * 3;
const CANVAS_SIZE = 620;

function loadRecent(): string[] {
  try {
    const raw = JSON.parse(localStorage.getItem(RECENT_KEY) ?? '[]');
    return Array.isArray(raw) ? raw.filter((word): word is string => typeof word === 'string') : [];
  } catch {
    return [];
  }
}

function remember(words: readonly string[]): void {
  const merged = [...words, ...loadRecent()];
  const unique = [...new Set(merged)].slice(0, RECENT_LIMIT);
  try {
    localStorage.setItem(RECENT_KEY, JSON.stringify(unique));
  } catch {
    // The game still works if storage is full.
  }
}

const INSTRUCTIONS: HowToPlayContent = {
  name: 'Vibe Doodle',
  intro: 'Fifteen words. Three, four or five seconds each. Then the room guesses the pictures.',
  sections: [
    {
      title: 'Draw fast',
      body: 'Everybody gets the same word at the same moment. Draw as much as you can before the clock reaches zero. The canvas locks for one second, then the next word arrives.',
    },
    {
      title: 'Draw from the phone or the app',
      body: 'A browser and the iOS app can sit in the same room. Drawings travel as pictures, so the phone, the browser and the iPad all see the same thing.',
    },
    {
      title: 'Guess the room',
      body: 'When everybody has finished drawing, the host starts guessing. Each picture is somebody else’s. A correct guess is one point for you and two for the artist.',
    },
  ],
  bullets: [
    { lead: 'Room', text: 'Fifteen words, then everybody guesses each other’s drawings.' },
    { lead: 'Canvas', text: 'One drawing per word. It locks when the clock reaches zero.' },
  ],
};

interface GalleryItem {
  word: number;
  wordText: string;
  artist: string;
  artistName: string;
  guesser: string;
  guesserName: string;
  guess: string;
  correct: boolean;
  url: string | null;
}

type DoodleCanvasHandle = {
  clear: () => void;
  exportPNG: () => string;
};

const DoodleCanvas = forwardRef<DoodleCanvasHandle, { disabled: boolean }>(
  function DoodleCanvas({ disabled }, ref) {
    const canvasRef = useRef<HTMLCanvasElement | null>(null);
    const drawingRef = useRef(false);
    const lastRef = useRef<{ x: number; y: number } | null>(null);
    const [hasInk, setHasInk] = useState(false);

    const clear = () => {
      const canvas = canvasRef.current;
      if (!canvas) return;
      const context = canvas.getContext('2d');
      if (!context) return;
      context.fillStyle = '#ffffff';
      context.fillRect(0, 0, canvas.width, canvas.height);
      setHasInk(false);
    };

    useEffect(() => {
      const canvas = canvasRef.current;
      if (!canvas) return;
      canvas.width = CANVAS_SIZE * 2;
      canvas.height = CANVAS_SIZE * 2;
      const context = canvas.getContext('2d');
      if (context) {
        context.lineCap = 'round';
        context.lineJoin = 'round';
        context.strokeStyle = '#101018';
        context.lineWidth = 10;
        context.fillStyle = '#ffffff';
        context.fillRect(0, 0, canvas.width, canvas.height);
      }
    }, []);

    useImperativeHandle(ref, () => ({
      clear,
      exportPNG: () => canvasRef.current?.toDataURL('image/png') ?? '',
    }));

    function point(event: React.PointerEvent<HTMLCanvasElement>) {
      const canvas = canvasRef.current;
      if (!canvas) return { x: 0, y: 0 };
      const rect = canvas.getBoundingClientRect();
      return {
        x: (event.clientX - rect.left) * (canvas.width / rect.width),
        y: (event.clientY - rect.top) * (canvas.height / rect.height),
      };
    }

    function down(event: React.PointerEvent<HTMLCanvasElement>) {
      if (disabled) return;
      event.preventDefault();
      event.currentTarget.setPointerCapture(event.pointerId);
      drawingRef.current = true;
      const at = point(event);
      lastRef.current = at;
      const context = canvasRef.current?.getContext('2d');
      if (!context) return;
      context.beginPath();
      context.arc(at.x, at.y, 5, 0, Math.PI * 2);
      context.fillStyle = '#101018';
      context.fill();
      setHasInk(true);
    }

    function move(event: React.PointerEvent<HTMLCanvasElement>) {
      if (!drawingRef.current || disabled) return;
      event.preventDefault();
      const at = point(event);
      const last = lastRef.current ?? at;
      const context = canvasRef.current?.getContext('2d');
      if (!context) return;
      context.beginPath();
      context.moveTo(last.x, last.y);
      context.lineTo(at.x, at.y);
      context.stroke();
      lastRef.current = at;
    }

    function up() {
      drawingRef.current = false;
      lastRef.current = null;
    }

    return (
      <canvas
        ref={canvasRef}
        className="doodle__canvas"
        data-ink={hasInk}
        aria-label="Drawing canvas"
        onPointerDown={down}
        onPointerMove={move}
        onPointerUp={up}
        onPointerCancel={up}
        onPointerLeave={up}
        onContextMenu={(event) => event.preventDefault()}
      />
    );
  },
);

function VibeDoodle() {
  const id = useMemo(() => playerId(), []);
  const [gameId, setGameId] = useState<string | null>(null);
  const [isHost, setIsHost] = useState(false);
  const [joinCode, setJoinCode] = useState('');
  const [joinError, setJoinError] = useState('');
  const [snapshot, setSnapshot] = useState<DoodleSnapshot>(EMPTY_SNAPSHOT);
  const [rulesOpen, setRulesOpen] = useState(false);
  const [askingForName, setAskingForName] = useState(false);
  const pendingAction = useRef<(() => void) | null>(null);
  const [, setName] = useState(() => playerName());
  const [serverOffset, setServerOffset] = useState(0);
  const [now, setNow] = useState(() => Date.now());
  const [savedCount, setSavedCount] = useState(0);
  const [notice, setNotice] = useState<string | null>(null);

  const [guessText, setGuessText] = useState('');
  const [guessResult, setGuessResult] = useState<null | {
    correct: boolean;
    word: string;
    artistName: string;
    artistIsMe: boolean;
  }>(null);
  const [currentImage, setCurrentImage] = useState<null | {
    word: number;
    artist: string;
    url: string | null;
  }>(null);
  const [loadingDrawing, setLoadingDrawing] = useState(false);
  // Words whose picture is not coming: the artist left before it uploaded, or
  // the room refused it. They are skipped rather than waited on.
  const [skippedWords, setSkippedWords] = useState<Set<number>>(() => new Set());
  // Seconds of the room's clock this player skips: a returning drawer continues
  // from the first word they have not drawn instead of wherever the room is.
  const [drawShift, setDrawShift] = useState(0);
  const [gallery, setGallery] = useState<GalleryItem[] | null>(null);
  const [galleryOpen, setGalleryOpen] = useState(false);

  const canvasRef = useRef<DoodleCanvasHandle | null>(null);
  const lastCanvasWord = useRef<number | null>(null);
  const uploadedWords = useRef(new Set<number>());
  const savedWords = useRef(new Set<number>());
  const markedDone = useRef(false);
  const markedGuessDone = useRef(false);
  const rememberedSeed = useRef<number | null>(null);
  const reportedFinish = useRef(false);

  const me = gameId ? shortIdForGame(id, gameId) : null;
  const planPlayers = useMemo(() => {
    const list = snapshot.guessers.length > 0
      ? snapshot.guessers
      : Object.keys(snapshot.players);
    return [...new Set(list)].sort();
  }, [snapshot.guessers, snapshot.players]);
  const words = useMemo(() => (snapshot.seed == null ? [] : draw(snapshot.seed)), [snapshot.seed]);
  // The cast is fixed when drawing starts; anybody who leaves is still one of
  // the round's artists, so their pictures are still dealt to the people here.
  const roster = useMemo(
    () => (snapshot.roster.length > 0 ? snapshot.roster : planPlayers),
    [snapshot.roster, planPlayers],
  );
  const plan = useMemo<DoodlePlan | null>(() => {
    if (snapshot.seed == null || words.length < WORD_COUNT || planPlayers.length === 0) return null;
    return makePlan(snapshot.seed, roster, planPlayers, words);
  }, [snapshot.seed, words, planPlayers, roster]);

  const myShort = me;
  const host = snapshot.host ? snapshot.host === myShort : isHost;
  const isGuesser = Boolean(plan && myShort && plan.players.includes(myShort));
  const isMyDrawingDone = Boolean(myShort && snapshot.drawingDone.has(myShort));
  const allDrawingsDone = planPlayers.length > 0
    && planPlayers.every((player) => snapshot.drawingDone.has(player));
  const drawingsIn = planPlayers.filter((player) => snapshot.drawingDone.has(player)).length;
  // Everybody in the room guesses, finished drawing or not: somebody whose
  // pictures never arrived is still part of the game.
  const presentPlayers = useMemo(
    () => Object.keys(snapshot.players).sort(),
    [snapshot.players],
  );
  const completedWords = useMemo(() => {
    const set = new Set<number>();
    for (const key of Object.keys(snapshot.guesses[myShort ?? ''] ?? {})) set.add(Number(key));
    return set;
  }, [snapshot.guesses, myShort]);
  const myGuessingDone = Boolean(myShort && snapshot.guessingDone.has(myShort));
  const myRemaining = plan && myShort
    ? sequence(plan, myShort)
      .filter((item) => !completedWords.has(item.word) && !skippedWords.has(item.word))
    : [];
  // A room's memory of names, with the players who are here now on top: when
  // somebody leaves, their name stays and the results do not print a short id.
  const names = useMemo(
    () => ({ ...snapshot.names, ...snapshot.players }),
    [snapshot.names, snapshot.players],
  );
  const allGuessingDone = plan !== null
    && plan.players.some((player) => snapshot.players[player] !== undefined)
    && plan.players
      .filter((player) => snapshot.players[player] !== undefined)
      .every((player) => snapshot.guessingDone.has(player));
  const results = useMemo<DoodleStanding[]>(() => {
    if (!plan || !allGuessingDone) return [];
    return standings(plan, snapshot.guesses, names, myShort);
  }, [plan, allGuessingDone, snapshot.guesses, names, myShort]);
  const myStanding = results.find((standing) => standing.playerID === myShort) ?? null;

  const elapsed = snapshot.drawStartedAt && snapshot.phase === 'drawing'
    ? (now + serverOffset * 1000 - snapshot.drawStartedAt) / 1000 - drawShift
    : -1;
  const moment: DoodleMoment = snapshot.phase === 'drawing'
    ? momentAt(elapsed, snapshot.drawSeconds)
    : { kind: 'before' };
  const activeWord = moment.kind === 'drawing' || moment.kind === 'pause' ? moment.word : null;
  const isLive = moment.kind === 'drawing' && !isMyDrawingDone;

  // The room's server clock, so all phones and browsers agree on the window.
  useEffect(() => observeServerOffset(setServerOffset), []);
  useEffect(() => {
    const timer = window.setInterval(() => setNow(Date.now()), 100);
    return () => window.clearInterval(timer);
  }, []);

  // Open a room from a shared link.
  useEffect(() => {
    const wanted = normaliseGameCode(new URLSearchParams(window.location.search).get('game') ?? '');
    if (!wanted || gameId) return;
    withName(() => {
      void joinGame(wanted, id, playerName())
        .then(() => {
          setIsHost(isHosting(wanted));
          setGameId(wanted);
          window.history.replaceState({}, '', `/doodle?game=${wanted}`);
        })
        .catch(() => setJoinError('No game with that code'));
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    if (!gameId) return undefined;
    return observeGame(gameId, setSnapshot);
  }, [gameId]);

  // A locked phone drops the Realtime Database socket, and `onDisconnect`
  // removes the roster entry. Put it back whenever the socket returns; the
  // drawings are still there, so the room must not stay at zero players.
  useEffect(() => {
    if (!gameId) return undefined;
    return observePresence(gameId, id, playerName());
  }, [gameId, id]);

  useEffect(() => {
    if (!gameId) return undefined;
    return () => removePresence(gameId, id);
  }, [gameId, id]);

  // Fill in names the room is missing for the players in it. A client that
  // joined before `names` existed never wrote one, and a room whose web players
  // came and went then showed their short ids for the rest of the evening.
  const offeredNames = useRef(new Set<string>());
  useEffect(() => {
    if (!gameId) return;
    for (const [player, name] of Object.entries(snapshot.players)) {
      if (snapshot.names[player] || offeredNames.current.has(player)) continue;
      offeredNames.current.add(player);
      void rememberName(gameId, player, name).catch(() => undefined);
    }
  }, [gameId, snapshot.players, snapshot.names]);

  // A round is remembered locally when it starts: the host uses it to avoid
  // dealing the same words next time.
  useEffect(() => {
    if (snapshot.phase !== 'drawing' || snapshot.seed == null || words.length === 0) return;
    if (rememberedSeed.current === snapshot.seed) return;
    rememberedSeed.current = snapshot.seed;
    remember(words);
    trackGameStart(GAMES.doodle, { mode: 'shared' });
    uploadedWords.current.clear();
    savedWords.current.clear();
    setSavedCount(0);
    markedDone.current = false;
    lastCanvasWord.current = null;
    setSkippedWords(new Set());
    setDrawShift(0);
  }, [snapshot.phase, snapshot.seed, words]);

  // Anything still on this device is worth another try: a connection that has
  // come back, a tab that was reloaded mid-round, or uploads that ran out of
  // attempts while the phone was in somebody's pocket.
  useEffect(() => {
    if (!gameId || snapshot.seed == null) return;
    const seed = snapshot.seed;
    // What this device already drew this round counts as drawn, even if the
    // tab has been reloaded since: otherwise a reload would leave the browser
    // short of fifteen words and it would never say it was finished.
    for (const word of recordedWords(gameId, seed)) uploadedWords.current.add(word);
    if (uploadedWords.current.size === WORD_COUNT) markDrawingFinished();
    for (const [word, dataURL] of Object.entries(pendingDrawings(gameId, seed))) {
      uploadWord(Number(word), dataURL, seed);
    }
    // `uploadWord` is rebuilt every render; the room and the round are what
    // matter here.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [gameId, snapshot.seed, snapshot.phase]);

  // A player who comes back to a round already under way picks up at the first
  // word they have not drawn. The room's clock moved on without them; theirs
  // starts where they left off, so the words they missed do not swallow the
  // ones they still have.
  useEffect(() => {
    if (!gameId || snapshot.seed == null || snapshot.phase !== 'drawing') return undefined;
    let cancelled = false;
    const seed = snapshot.seed;
    void drawnWords(gameId, id).then((drawn) => {
      if (cancelled) return;
      for (const word of drawn) uploadedWords.current.add(word);
      for (const word of recordedWords(gameId, seed)) uploadedWords.current.add(word);
      if (uploadedWords.current.size === WORD_COUNT) markDrawingFinished();

      const firstMissing = Array.from({ length: WORD_COUNT }, (_, index) => index)
        .find((index) => !uploadedWords.current.has(index));
      if (firstMissing === undefined || firstMissing === 0 || snapshot.drawStartedAt == null) return;
      const elapsedNow = (Date.now() + serverOffset * 1000 - snapshot.drawStartedAt) / 1000;
      setDrawShift(Math.max(0, elapsedNow - firstMissing * cycleSeconds(snapshot.drawSeconds)));
    }).catch(() => undefined);
    return () => { cancelled = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [gameId, snapshot.seed, snapshot.phase]);

  // Draw one word at a time, and upload the picture as the word locks. The
  // canvas is exported synchronously, before the next word clears it.
  useEffect(() => {
    if (snapshot.phase !== 'drawing') return;
    if (isMyDrawingDone) return;

    const current = activeWord;
    if (current === lastCanvasWord.current) {
      if (current != null && moment.kind === 'pause') {
        captureWord(current, canvasRef.current?.exportPNG() ?? '');
      }
      return;
    }

    if (lastCanvasWord.current != null) {
      const previous = lastCanvasWord.current;
      captureWord(previous, canvasRef.current?.exportPNG() ?? '');
    }
    lastCanvasWord.current = current;
    canvasRef.current?.clear();
    if (current != null && moment.kind === 'pause') {
      captureWord(current, canvasRef.current?.exportPNG() ?? '');
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [activeWord, moment.kind, snapshot.phase, isMyDrawingDone]);

  useEffect(() => {
    if (snapshot.phase !== 'drawing' || activeWord != null || isMyDrawingDone) return;
    if (lastCanvasWord.current != null) {
      captureWord(lastCanvasWord.current, canvasRef.current?.exportPNG() ?? '');
      lastCanvasWord.current = null;
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [activeWord, snapshot.phase, isMyDrawingDone]);

  // Guessing: load the next picture this player has not answered.
  const nextWord = myRemaining[0]?.word ?? null;
  const nextArtist = nextWord != null ? plan?.artists[nextWord]?.[myShort ?? ''] ?? null : null;

  useEffect(() => {
    if (snapshot.phase !== 'guessing' || !gameId || !plan || !myShort || !isGuesser) return;
    if (guessResult) return;
    if (myGuessingDone || nextWord == null || nextArtist == null) {
      setCurrentImage(null);
      if (!myGuessingDone && !markedGuessDone.current) {
        markedGuessDone.current = true;
        void markGuessingDone(gameId, id).catch(() => setNotice('Could not finish guessing.'));
      }
      return;
    }
    if (currentImage?.word === nextWord && currentImage.artist === nextArtist) return;

    let cancelled = false;
    setLoadingDrawing(true);
    setCurrentImage(null);
    void fetchDrawing(gameId, nextArtist, nextWord)
      .then((drawing) => {
        if (cancelled) return;
        setCurrentImage({
          word: nextWord,
          artist: nextArtist,
          url: drawing.format === 'png' ? `data:image/png;base64,${drawing.data}` : null,
        });
        setLoadingDrawing(false);
      })
      .catch((error: unknown) => {
        if (cancelled) return;
        setLoadingDrawing(false);
        if (error instanceof MissingDrawing) {
          // Nothing to retry: move on, or this round never ends.
          setSkippedWords((current) => new Set(current).add(nextWord));
          setNotice('A picture was missing, so that one was skipped.');
          return;
        }
        setNotice('That drawing could not be loaded.');
      });
    return () => { cancelled = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [snapshot.phase, gameId, plan, myShort, isGuesser, myGuessingDone, nextWord, nextArtist, guessResult]);

  // Report the finish once per round.
  useEffect(() => {
    if (!allGuessingDone || reportedFinish.current) return;
    reportedFinish.current = true;
    trackGameFinish(GAMES.doodle, { mode: 'shared', outcome: 'completed' });
  }, [allGuessingDone]);

  function withName(action: () => void) {
    if (playerName().trim()) {
      action();
      return;
    }
    pendingAction.current = action;
    setAskingForName(true);
  }

  function submitName(chosen: string | null) {
    setAskingForName(false);
    if (chosen) {
      setPlayerName(chosen);
      setName(chosen);
    }
    const action = pendingAction.current;
    pendingAction.current = null;
    action?.();
  }

  function create() {
    withName(() => {
      const newId = makeGameCode();
      const seed = seedAvoiding(loadRecent());
      void createGame(newId, seed, playerName(), id, 5)
        .then(() => {
          hostedGame(newId);
          setIsHost(true);
          setGameId(newId);
          setSnapshot(EMPTY_SNAPSHOT);
          window.history.replaceState({}, '', `/doodle?game=${newId}`);
        })
        .catch(() => setJoinError('Could not start a game. Check your connection.'));
    });
  }

  function join(code: string) {
    const wanted = normaliseGameCode(code);
    if (!wanted) return;
    withName(() => {
      void joinGame(wanted, id, playerName())
        .then(() => {
          setIsHost(isHosting(wanted));
          setGameId(wanted);
          setSnapshot(EMPTY_SNAPSHOT);
          window.history.replaceState({}, '', `/doodle?game=${wanted}`);
        })
        .catch(() => setJoinError('No game with that code, or it has already started.'));
    });
  }

  function leave() {
    if (gameId) {
      removePresence(gameId, id);
      clearDrawings(gameId);
    }
    setGameId(null);
    setIsHost(false);
    setSnapshot(EMPTY_SNAPSHOT);
    setJoinCode('');
    setJoinError('');
    setNotice(null);
    setGuessText('');
    setGuessResult(null);
    setCurrentImage(null);
    setGallery(null);
    setGalleryOpen(false);
    window.history.replaceState({}, '', '/doodle');
  }

  function captureWord(word: number, dataURL: string): void {
    if (!gameId || snapshot.seed == null || !dataURL || uploadedWords.current.has(word)) return;
    const seed = snapshot.seed;
    uploadedWords.current.add(word);

    // Being finished is a local fact: the room must not wait on an upload,
    // which is exactly what left a whole room waiting on one lost picture.
    if (uploadedWords.current.size === WORD_COUNT) markDrawingFinished();
    void (async () => {
      // Shrunk before it is stored or sent: the room refuses a picture over its
      // size limit, and a refusal is not something a retry can fix.
      const fitted = await fitDrawing(dataURL);
      saveDrawing(gameId, seed, word, fitted);
      uploadWord(word, fitted, seed);
    })();
  }

  /** Sends one picture, backing off rather than giving up at the first miss. */
  function uploadWord(word: number, dataURL: string, seed: number): void {
    if (!gameId) return;
    void (async () => {
      for (let attempt = 0; attempt < 8; attempt += 1) {
        try {
          await uploadDrawing(gameId, id, word, dataURL, CANVAS_SIZE, CANVAS_SIZE);
          savedWords.current.add(word);
          setSavedCount(savedWords.current.size);
          markDrawingSent(gameId, seed, word);
          return;
        } catch {
          await new Promise((resolve) => setTimeout(resolve, 500 * 2 ** attempt));
        }
      }
      setNotice('A drawing is still waiting to be sent. It is saved on this device.');
    })();
  }

  /** Tells the room this player has finished drawing, however the uploads go. */
  function markDrawingFinished(): void {
    if (!gameId || markedDone.current) return;
    markedDone.current = true;
    void (async () => {
      for (let attempt = 0; attempt < 6; attempt += 1) {
        try {
          await markDrawingDone(gameId, id);
          return;
        } catch {
          await new Promise((resolve) => setTimeout(resolve, 750 * (attempt + 1)));
        }
      }
      markedDone.current = false;
      setNotice('Could not tell the room you are finished. Check the connection.');
    })();
  }

  async function sendGuess() {
    if (!gameId || !plan || !myShort || !currentImage || guessResult) return;
    const text = guessText.trim();
    if (!text) return;
    const word = currentImage.word;
    const answer = plan.words[word];
    const correct = matches(text, answer);
    const artistName = nameOf(snapshot, currentImage.artist);
    setGuessResult({
      correct,
      word: answer,
      artistName,
      artistIsMe: currentImage.artist === myShort,
    });
    setGuessText(text);
    try {
      await submitGuess(gameId, id, word, text, currentImage.artist);
    } catch {
      setGuessResult(null);
      setNotice('Your guess could not be sent.');
    }
  }

  function nextGuess() {
    setGuessResult(null);
    setGuessText('');
    setCurrentImage(null);
  }

  async function showGallery() {
    if (!gameId || !plan) return;
    setNotice(null);
    try {
      const drawings = await fetchAllDrawings(gameId);
      const items: GalleryItem[] = [];
      const galleryPlayers: string[] = plan.players;
      for (const word of plan.order) {
        for (const guesserId of galleryPlayers) {
          const artist = plan.artists[word]?.[guesserId];
          if (!artist) continue;
          const guess = snapshot.guesses[guesserId]?.[word];
          const drawing = drawings[artist]?.[word];
          if (!drawing) continue;
          items.push({
            word,
            wordText: plan.words[word],
            artist,
            artistName: nameOf(snapshot, artist),
            guesser: guesserId,
            guesserName: nameOf(snapshot, guesserId),
            guess: guess?.text ?? '',
            correct: Boolean(guess && matches(guess.text, plan.words[word])),
            url: drawing.format === 'png' ? `data:image/png;base64,${drawing.data}` : null,
          });
        }
      }
      setGallery(items);
      setGalleryOpen(true);
    } catch {
      setNotice('The drawings could not be loaded.');
    }
  }

  function anotherRound() {
    if (!gameId || !host) {
      leave();
      return;
    }
    const seed = seedAvoiding(loadRecent());
    void playAgain(gameId, seed)
      .then(() => {
        reportedFinish.current = false;
        markedGuessDone.current = false;
        setGallery(null);
        setGalleryOpen(false);
        setNotice(null);
      })
      .catch(() => setNotice('Could not start another round.'));
  }

  const code = gameId ?? null;
  const subtitle = gameId
    ? `${Object.keys(snapshot.players).length} player${Object.keys(snapshot.players).length === 1 ? '' : 's'} · code ${code}`
    : 'Fifteen words. Draw fast, then guess the room’s pictures.';

  if (!gameId) {
    return (
      <div className="doodle">
        <GameHeader prefix="doodle" title="VIBE DOODLE" subtitle={subtitle} />
        <main className="doodle__lobby">
          <SharedLobby
            prefix="doodle"
            blurb="Everybody draws the same fifteen words, then guesses each other’s pictures. Phone, browser and iPad can share a room."
            joinCode={joinCode}
            joinError={joinError}
            onJoinCode={setJoinCode}
            onJoin={join}
            onRules={() => setRulesOpen(true)}
          >
            <LobbyCard
              title="Start a room"
              blurb="Share the code. Everybody draws, then guesses."
              onClick={create}
            />
          </SharedLobby>
        </main>
        {rulesOpen && (
          <HowToPlay content={INSTRUCTIONS} onClose={() => setRulesOpen(false)} />
        )}
        {askingForName && <NamePrompt onSubmit={submitName} />}
        <GameMessage text={notice} />
      </div>
    );
  }

  const phase = snapshot.phase;
  const playerCount = Object.keys(snapshot.players).length;

  return (
    <div className="doodle">
      <GameHeader
        prefix="doodle"
        title="VIBE DOODLE"
        subtitle={subtitle}
        onBack={leave}
        backLabel="Leave game"
        code={code}
      >
        <SupportButton />
      </GameHeader>

      {phase === 'lobby' && (
        <main className="doodle__room">
          <GameCodeBadge
            code={code ?? ''}
            hint="Everyone opens Vibe Doodle and joins with this code."
            identifier="doodle.code"
          />
          <section className="doodle__players" aria-label="Players">
            <h2>In the room</h2>
            {Object.entries(snapshot.players).map(([player, name]) => (
              <p key={player} className="doodle__player">
                <span>{name}</span>
                {player === snapshot.host && <em>host</em>}
                {player === myShort && <small>you</small>}
              </p>
            ))}
          </section>
          {host ? (
            <>
              <div className="doodle__seconds" role="group" aria-label="Draw time">
                <span>Seconds per word</span>
                {ALLOWED_DRAW_SECONDS.map((seconds) => (
                  <button
                    key={seconds}
                    type="button"
                    className="doodle__second"
                    data-on={snapshot.drawSeconds === seconds}
                    onClick={() => void setDrawSeconds(gameId, seconds)}
                  >
                    {seconds}s
                  </button>
                ))}
              </div>
              <button
                type="button"
                className="doodle__primary"
                onClick={() => void startDrawing(gameId, Object.keys(snapshot.players).sort())}
              >
                Start drawing
              </button>
            </>
          ) : (
            <p className="doodle__waiting">Waiting for the host to start…</p>
          )}
          <p className="doodle__hint">
            {playerCount === 1
              ? 'You can start alone: draw all fifteen, then guess your own pictures.'
              : 'When everybody has joined, the host starts the round.'}
          </p>
        </main>
      )}

      {phase === 'drawing' && !isMyDrawingDone && (
        <main className="doodle__play">
          <div className="doodle__wordline">
            {/* No DRAW/STOP pill: a long word ran underneath it, and the
                locked state is already the STOP screen over the canvas. */}
            <h2>{activeWord == null ? 'GET READY' : words[activeWord]?.toUpperCase()}</h2>
          </div>
          <div className="doodle__canvas-wrap" data-locked={!isLive}>
            <DoodleCanvas ref={canvasRef} disabled={!isLive} />
            {!isLive && (
              <div className="doodle__stop">
                <strong>{isMyDrawingDone ? 'DONE' : 'STOP'}</strong>
                <span>
                  {moment.kind === 'pause'
                    ? `Next word in ${Math.max(1, Math.ceil(moment.nextIn))}`
                    : 'Waiting for the room'}
                </span>
              </div>
            )}
          </div>
          <p className="doodle__saved">{savedCount} of {WORD_COUNT} drawings saved</p>
          {host && (
            <button type="button" className="doodle__primary"
                    onClick={() => void startGuessing(gameId, presentPlayers)}>
              Start guessing
            </button>
          )}
        </main>
      )}

      {phase === 'drawing' && isMyDrawingDone && (
        <main className="doodle__waiting-screen">
          <h2>Drawings in</h2>
          <p>{allDrawingsDone
            ? 'Waiting for the rest of the room.'
            : `${drawingsIn} of ${planPlayers.length} players finished drawing. You can start without the rest — pictures that never arrive are skipped.`}</p>
          {host && (
            <button type="button" className="doodle__primary"
                    onClick={() => void startGuessing(gameId, presentPlayers)}>
              Start guessing
            </button>
          )}
        </main>
      )}

      {phase === 'guessing' && !allGuessingDone && isGuesser && (
        <main className="doodle__guess">
          <div className="doodle__guess-heading">
            <h2>
              {currentImage ? `Picture ${completedWords.size + 1} of ${WORD_COUNT}` : 'Loading picture…'}
            </h2>
            <span>{completedWords.size} of {WORD_COUNT} guessed</span>
          </div>
          {currentImage ? (
            <>
              {currentImage.url ? (
                <img className="doodle__picture" src={currentImage.url} alt="A drawing to guess" />
              ) : (
                <p className="doodle__picture doodle__picture--missing">
                  This picture was drawn in the app in the old format and cannot be shown here.
                </p>
              )}
              <form
                className="doodle__guess-form"
                onSubmit={(event) => { event.preventDefault(); void sendGuess(); }}
              >
                <input
                  value={guessText}
                  onChange={(event) => setGuessText(event.target.value)}
                  placeholder="What is it?"
                  maxLength={60}
                  disabled={Boolean(guessResult)}
                  autoComplete="off"
                  // A guess is a word, not a sentence: autocorrect used to
                  // rewrite a correctly spelt guess into a different word on
                  // the way in, and there is no way back from that.
                  autoCorrect="off"
                  autoCapitalize="none"
                  spellCheck={false}
                />
                <button
                  type="submit"
                  className="doodle__primary"
                  disabled={!guessText.trim() || Boolean(guessResult)}
                >
                  Guess
                </button>
              </form>
              {guessResult && (
                <section className="doodle__result" data-correct={guessResult.correct}>
                  <strong>{guessResult.correct ? 'Got it!' : 'Not quite'}</strong>
                  <p>
                    It was <b>{guessResult.word}</b>
                    {guessResult.artistIsMe
                      ? ' — that one was yours.'
                      : `, drawn by ${guessResult.artistName}.`}
                  </p>
                  <p>
                    {guessResult.correct
                      ? `+1 for you${guessResult.artistIsMe ? '' : ` · +2 for ${guessResult.artistName}`}`
                      : 'No points this time.'}
                  </p>
                  <button type="button" className="doodle__primary" onClick={nextGuess}>
                    Next
                  </button>
                </section>
              )}
            </>
          ) : (
            <p className="doodle__waiting">{loadingDrawing ? 'Loading…' : 'Waiting for the room…'}</p>
          )}
        </main>
      )}

      {phase === 'guessing' && !allGuessingDone && !isGuesser && (
        <main className="doodle__waiting-screen">
          <h2>Guessing</h2>
          <p>Waiting for the guessers to finish.</p>
        </main>
      )}

      {phase === 'guessing' && allGuessingDone && (
        <main className="doodle__results">
          <RoundOver
            title={myStanding?.rank === 1 ? 'You won!' : 'The room has spoken'}
            detail={myStanding ? `You scored ${myStanding.total} point${myStanding.total === 1 ? '' : 's'}.` : undefined}
            primaryLabel={host ? 'Play again' : 'Back to games'}
            onPrimary={anotherRound}
            secondaryLabel={gallery ? undefined : 'Look at the drawings'}
            onSecondary={gallery ? undefined : () => void showGallery()}
          >
            <ol className="doodle__standings">
              {results.map((standing) => (
                <li key={standing.playerID} data-me={standing.isMe}>
                  <span>#{standing.rank}</span>
                  <strong>{standing.name}</strong>
                  <span>{standing.total} points</span>
                </li>
              ))}
            </ol>
          </RoundOver>
          {galleryOpen && gallery && (
            <section className="doodle__gallery" aria-label="The drawings">
              {gallery.map((item) => (
                <figure key={`${item.artist}-${item.word}-${item.guesser}`}>
                  {item.url ? <img src={item.url} alt={item.wordText} /> : <div className="doodle__gallery-missing">Old format</div>}
                  <figcaption>
                    <b>{item.wordText}</b>
                    <span>Drawn by {item.artistName}</span>
                    <span>
                      {item.guesserName}: {item.guess || '—'} {item.correct ? '✓' : ''}
                    </span>
                  </figcaption>
                </figure>
              ))}
            </section>
          )}
        </main>
      )}

      {rulesOpen && <HowToPlay content={INSTRUCTIONS} onClose={() => setRulesOpen(false)} />}
      {askingForName && <NamePrompt onSubmit={submitName} />}
      <GameMessage text={notice} />
    </div>
  );
}

function NamePrompt({ onSubmit }: { onSubmit: (name: string | null) => void }) {
  const [draft, setDraft] = useState('');
  const trimmed = draft.trim();
  return (
    <div className="doodle__overlay">
      <form
        className="doodle__name-card"
        onSubmit={(event) => {
          event.preventDefault();
          if (trimmed) onSubmit(trimmed);
        }}
      >
        <h2>What should we call you?</h2>
        <p>So the room knows whose drawing they are guessing.</p>
        <input
          value={draft}
          onChange={(event) => setDraft(event.target.value)}
          placeholder="Your name"
          maxLength={MAX_NAME_LENGTH}
          autoFocus
          autoComplete="off"
        />
        <button type="submit" className="doodle__primary" disabled={!trimmed}>Save</button>
        <button type="button" className="doodle__link" onClick={() => onSubmit(null)}>Not now</button>
      </form>
    </div>
  );
}

export default VibeDoodle;
