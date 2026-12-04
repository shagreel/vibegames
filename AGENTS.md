# Notes for whoever works on this next

The product is seven games sharing one suite, not seven apps that happen to live
in one repository. **Reach for the shared piece before you write a new one.** If
a screen needs a header, a room code, a share button, an invitation, a name
prompt, a settings sheet, a "how to play" page or a lobby, it already has one,
and the copy you are about to write is the next thing to drift.

That is not a style preference. The two notes this file was written after were
both a game that had rebuilt something:

- Vibe Doodle grew its own share capsule beside the room code, while every other
  game put the system `ShareLink` in the header as a bare icon. The note: *"the
  share button is not using the same visuals and code as the other games."*
- The web Doodle guess button was filled with `var(--ink)` and lettered with
  `var(--paper)` — a token no stylesheet defines — so it was a black box with no
  word on it. The palette already had `--ink-muted`, `--page` and the game's own
  `.doodle__primary`.

## The header, and what goes in its corner

One header per platform, and a game fills in the corner — nothing else.

| | iOS | web |
| --- | --- | --- |
| Header | `GameHeaderBar` (`Sources/Features/Home/`) | `GameHeader` (`web/src/hub/`) |
| Heart | `SupportButton(game:)` | `SupportButton` |
| Settings | `GameSettingsButton(prefix:)` | `SettingsButton(prefix=…)` |
| Share | `ShareGameButton(game:prefix:code:)` | free — the header's `code={gameId}` opens `RoomCodeSheet`, whose "Copy the link" is the share |
| Room code | `· code TRAM PUFF` on the subtitle | the code button the header draws from `code` |

The corner order is **heart, settings, share**, on every screen. The share button
is `ShareGameButton` (`Sources/Features/Home/`) — a bare `square.and.arrow.up` in
a `VibeIconButtonStyle` circle, with the invitation worded by `GameInvite`:

```swift
SupportButton(game: .<game>)
GameSettingsButton(prefix: "<game>") { … }
ShareGameButton(game: .<game>, prefix: "<game>", code: model.sharedGameID)
```

Do not write a `ShareLink` by hand. The component exists because six games had
six copies, one of which had become a labelled capsule beside the room code —
and because the plain `ShareLink` has an iPad problem worth not rediscovering:
unconstrained, it claims touches **left of its own arrow**, over the settings
button, so a tap on the sliders does nothing. `ShareGameButton` bounds itself to
the circle it paints, which is what makes the corner reliable.

## The invitation

`GameInvite.text(game:code:)` (`Sources/Model/GameInvite.swift`) is the only
place the words live, and every invite carries **the link and the code**:
`https://play.vibegames.party/<game>?game=<code>` for the person on a browser,
`TRAM PUFF` for the person with the app open. A hand-written share string is how
a game sends somebody to a page that does not exist.

`Tests/GameInviteTests.swift` holds the route table, with the website's
`web/src/App.tsx` on the other side of it. A new game goes in both.

## Checking a new game against this

- Does it render `GameHeaderBar` / `GameHeader`, or its own top strip?
- Is the share `ShareGameButton`, in the corner, after heart and settings?
- Does its invite come from `GameInvite`, link included, on iOS and on the web?
- Is the room code the header's, or a badge the game drew beside the title?
- Does it reuse `Lobby`, `HowToPlay`, `NamePromptView`, `GameSettings`,
  `GameCodeBadge`, `RoundOver` and the theme tokens — or restate them?
- Do its colours come from `web/src/index.css` / `VibeTheme`, with no
  `var(--token)` that nothing defines? (`web/src/test/styles.test.ts` fails the
  build if one appears.)

The same rules, in the product's voice, are under **Adding another game** in
`README.md`.

## Rooms forget people, not their names

`doodle/{gameId}/players/{short}` is presence: it comes and goes with the
connection. `names/{short}` is identity, written when somebody joins and never
removed. Results, the gallery and the guessing screen all read the name through
`snapshot.name(of:)` (iOS) or `nameOf()` (web), which prefer presence and fall
back to the memory — otherwise everything that happens after somebody closes the
app calls them `a1b2c3d4`. The rules allow exactly that one extra node.

The same shape applies anywhere a room shows who did what: keep the identity and
the presence apart, or leaving becomes a rename.

## Being finished is a local fact

A drawing is saved on the device the moment the word locks — `DoodleDrawingStore`
on iOS, `localDrawings` on the web — and only then uploaded. The artist marks
themselves done as soon as the words are drawn, not when the uploads are
acknowledged; the uploads retry with backoff, resume on reconnect, and are
retried from the local copy after a reload.

This is why Vibe Doodle had a room that could not move on: one picture that never
reached the server kept its artist "still drawing", and everybody else waited for
a player who had finished. Any networked step in a game should ask whether the
room can proceed without it. If a guesser is missing a picture that will never
arrive, there is a Skip — no dead ends.

## A room finishes, whatever happens to the people in it

The rule the room is built around: **a game must be able to end**. Waiting for
a player who has closed the app is not patience, it is a dead room.

- `meta/roster` is the cast, written once when drawing starts. Everybody in the
  room at that moment is in the round for good.
- `players` is presence and comes and goes; `names` never goes.
- The host starts guessing when the host decides, not when the last phone
  reports in. `canStartGuessing` does not look at who has finished.
- The plan is dealt from the **roster** (every picture that exists) to the
  **guessers** (everybody still here). A player who leaves still has their
  pictures shown; their own queue stops mattering.
- "Everybody has guessed" counts only the guessers still present. A player who
  leaves mid-round cannot block the results.
- A picture that is not in the room is **skipped** for the guesser who meets it,
  not retried forever. The same for one that was never uploaded.
- A player coming back mid-round is let in if the room remembers their name.
  Their drawing clock rewinds to the first word they have not drawn, so they
  play the rest rather than the room's leftovers.

The counterpart, and the reason this is not just "move on": nothing here makes
the room go faster than the people in it. The host can wait; the clock still
runs for everybody drawing; a player who is present is waited for.
