# Submitting to the App Store

Everything Apple asks for that can live in a repository is here. The rest is App
Store Connect, and the list below says which is which and in what order.

One decision in here was a judgement rather than a step — **the donation link**
— and it is settled: the app names the website and links nothing. The other
thing at the bottom is not a decision but a fact to be ready for: **Similar Vibe**
cannot be played by a reviewer with one device. Vibe Doodle can.

---

## What is already in the repository

| | |
| --- | --- |
| **Privacy policy URL** | `https://vibegames.party/privacy` — live, and linked from inside the app |
| **Support URL** | `https://vibegames.party/support` — live, with a working feedback box, and linked from inside the app |
| **Privacy manifest** | `Sources/PrivacyInfo.xcprivacy` — ships in the bundle; says what the app collects and declares the one required-reason API it uses |
| **Export compliance** | `ITSAppUsesNonExemptEncryption: false` in `project.yml` — no question at upload and no annual report |
| **Icon** | Rendered by `Tools/make_icon.swift`; there is a test that it is square, opaque and present |
| **Widget** | First Player widget extension, with its own privacy manifest; no separate listing metadata |
| **Screenshots** | `python3 Tools/appstore_shots.py "iPhone 17 Pro" iphone-6.3` and `… "iPad Pro 13-inch (M5)" ipad-13` |
| **Version** | 1.1.0 (build 25), in `project.yml` |
| **Devices** | iPhone **and** iPad (`TARGETED_DEVICE_FAMILY: "1,2"`), which is why an iPad screenshot set is required |
| **Firebase configuration** | The Release archive is checked for `GoogleService-Info.plist` — without it the app builds, launches, plays solo and has no multiplayer at all |
| **No in-app purchases** | Nothing to buy, no tip jar and no StoreKit configuration in the app; the product page carries no purchase |
| **Not present, on purpose** | No accounts, no sign-in, no ads, no advertising identifier, no tracking, no third-party content |

`python3 Tools/check_app_store.py` checks all of that, including that the two
URLs above are linked from the app and that the version on the support page
matches `project.yml`.

---

## What only you can do

In this order. Steps 1–4 are one-time setup; 5–11 are per submission.

1. **Apple Developer Program membership**, and the team already in `project.yml`
   (`2KBMDZ33ZL`).
2. **Agreements, Tax, and Banking** in App Store Connect: the free-apps agreement
   has to be active. A free app needs no tax or banking forms.
3. **The bundle id** `party.vibegames.VibeGames` in Certificates, Identifiers &
   Profiles, if it is not there already.
4. **Create the app record**: App Store Connect → My Apps → **+** → New App.
   Platform iOS, name **Vibe Games**, primary language English (U.S.), the bundle
   id above, SKU anything unique (`vibegames-ios`), Full Access.

   **The name is the one field that can be refused.** App names are unique across
   the store, so if "Vibe Games" is taken the record will not save — have a second
   choice ready. `Vibe Games: Party Night` and `Vibe Games — Pass and Play` both
   fit the 30-character limit; the name in the app and on the website does not
   have to change either way.
5. **Paste the listing** — the copy is below, with the character limits Apple
   enforces.
6. **App Privacy** — the answers are below. They have to match
   `Sources/PrivacyInfo.xcprivacy` and `site/privacy.html`; three answers to one
   question is three chances to disagree.
7. **Age rating** — the questionnaire answers are below.
8. **Screenshots** — upload from `.build/appstore/iphone-6.3/` and
   `.build/appstore/ipad-13/`. Apple takes at most **ten per size**, and the
   first three are the ones search results show.
9. **Upload the build**: `Tools/archive_app.sh` archives and exports an `.ipa`,
   then Xcode → Window → **Organizer** → Distribute App → App Store Connect →
   Upload. (`xcrun altool --upload-app` still works with an app-specific
   password, but Apple has been steering people to Organizer and Transporter for
   years, and Organizer is one click.)
10. **TestFlight yourself first.** Install the build from TestFlight and check
    the two links at the bottom of the heart panel open the pages they say they
    do — that is the only part of this the tests cannot check.
11. **Submit for review** with the review notes below. Add yourself as the
    contact; no demo account is needed because there are no accounts.

---

## The listing copy

**Name** (30): `Vibe Games Party` — the app and the website still say “Vibe Games”; the store name had to differ.

**Subtitle** (30): `Party games in your pocket`

**Promotional text** (170): `Party games for the whole table: describe it
without saying it, name three things, race a word or a puzzle, pair the numbers,
or take three cards that match.` — *157 characters. Can be changed any time
without a new build.*

**Keywords** (100, comma-separated, no spaces after commas):

```
family games,word game,guessing game,puzzle,trivia,charades,group game,pass and play,offline,numbers
```

**Description** (4000):

```
Party games for yourself or large groups.

Quick games you can play on your own in a spare five minutes, or pass
around a room with everyone on their own device. No accounts, no adverts,
and nothing to unlock.

SIMILAR VIBE — Describe it, don't say it.
Two teams, one word, and nobody wants to be holding it. One person is shown a
word and has to get their team to say it without saying it. Get it right and a
new word passes to somebody on the other team. The other team can see the word,
and has one enormous red BUZZ button.

VIBE DOODLE — Fifteen words, three to five seconds each.
The whole room draws the same words at the same time. The host sets the draw
time to three, four or five seconds — four by default. When the clock starts
you have that long to get the word down, beeps count you down, then the
canvas locks and clears for the next one. When every drawing is in, the host
starts the guessing: everybody gets fifteen pictures made by other people and
has to type the word they remember — close spellings and obvious synonyms
count — for one point to the guesser and two to the artist. After the ranking, a gallery shows every drawing with its word, artist
and the guess it was dealt to.

VIBE FIVE — Name three things before the buzzer.
A category, five seconds, and one device passed round the table. Name three
things that fit. Sounds easy until the clock is running.

WORD VIBE — Six guesses, one word.
Everyone gets the same word at the same time, and the first to solve it wins.
Colored hints tell you how close you are, in the way you already know.

NUMBER VIBE — Fill the grid, beat the room.
The same puzzle on every screen at the same time. Take your time, or race.

VIBE PAIRINGS — Find three cards that match.
Every card has four features and a trio is three cards where each feature is the
same across all three or different on all three. Find the most and you win.

VIBE TEN — Pair the numbers, clear the board.
Nine columns of numbers. Two match if they are the same or add up to ten, and
everything above them drops into the gap. Clear every number to win — and when
the board runs out of moves, reveal another row.

WHY IT IS FREE
I built these games for my own family. We play them in the evenings, and I wanted
to share them. The games are free: there is nothing to buy.

WORKS ON WHATEVER YOU HAVE
iPhone, iPad and any browser. The solo games and Vibe Five need no connection at
all — they are good on a train. Vibe Doodle is iPhone and iPad only, because it
is built around drawing with a finger or a Pencil.
```

**Support URL**: `https://vibegames.party/support`
**Marketing URL**: `https://vibegames.party/`
**Privacy policy URL**: `https://vibegames.party/privacy`
**Copyright**: `© 2026 <your name>` — *put the name you want on the listing here;
it is the one field in this file I cannot fill in.*

**What's new** (release notes for 1.1.0):

```
Vibe Doodle is here: draw fifteen words against a three-to-five-second clock,
then guess the pictures — on your own or with the room, play another round with
the same group from the ranking, look through the new gallery of everyone's
drawings, guess through close spellings and obvious synonyms, and let the host
choose 3, 4 or 5 seconds per word. Guessing is worth
1 point and the drawing is worth 2. Vibe Pairings keeps its table when
a round gets busy, the dice no longer show the previous roll after a quick
second shake, First Player is a widget, and feedback sends reliably even when
the connection drops.
```

**Category**: Games → **Family** primary, Games → **Word** secondary.

---

## App Privacy

Apple asks two questions per data type — is it linked to the person, and is it
used for tracking — and everything here is **no** to both. "Do you use data for
tracking?" is **No**, which is why the app never shows the tracking prompt.

| Data type | Linked to identity | Used for tracking | Purposes |
| --- | --- | --- | --- |
| Identifiers → Device ID | No | No | Analytics |
| Usage Data → Product Interaction | No | No | Analytics |
| Diagnostics → Crash Data | No | No | App Functionality |
| User Content → Customer Support | No | No | App Functionality |
| User Content → Other User Content | No | No | App Functionality |

Notes, because the form does not have room for them and a reviewer may ask:

- **Device ID** is the analytics installation identifier. There is no advertising
  identifier anywhere: the analytics SDK in `project.yml` is the
  `WithoutAdIdSupport` variant on purpose.
- **Product Interaction** is counts — which game started, solo or shared, whether
  it finished, the score, the seconds, which screen was opened. Never the words
  anybody guessed or described.
- **Customer Support** is the note somebody types in the feedback box. It is
  published as an issue on a public repository, which both the panel and the
  privacy page say in those words.
- **Other User Content** is the nickname, kept on the device and written into the
  game room so the other players can see whose turn it is; and the drawings and
  typed guesses in Vibe Doodle, which are visible only to the players in that
  private, code-invited room and are deleted with it.

---

## Age rating

The questionnaire answers, all of which are "no" or "none":

- Cartoon or fantasy violence, realistic violence, sexual content, nudity,
  profanity, alcohol/tobacco/drugs, gambling, horror, medical information: **none**
- **Unrestricted web access: No.** The app opens pages in Safari, outside the app;
  there is no browser inside it, and nowhere to type an address.
- **User-generated content: Yes, in a private room.** Vibe Doodle lets players
  draw pictures and type guesses that the other players in the same code-invited
  room can see. There is no public feed, no discovery, no strangers, no profile,
  and no way to send a picture to anybody outside the room. Rooms are deleted
  within a day. Answer the App Store Connect question **Yes** and paste the
  review note above; this may move the age rating from 4+ and the reviewer may
  ask how private-room content is handled.

With no other content descriptors that would come out at **4+**, but re-run the
questionnaire with the Vibe Doodle answer above; the private-room drawings may
change it.

---

## App Review Information

Suggested notes to paste in:

```
No account or sign-in: every game is playable immediately after opening.

Every game except Similar Vibe has a solo mode — Vibe Five, Word Vibe, Number
Vibe, Vibe Pairings, Vibe Ten and Vibe Doodle — so the app can be reviewed fully
on one device. Tap a game, then "Solo" or "Play on this device"; in Vibe Doodle,
start a room alone, draw all fifteen words, then guess your own pictures.

Similar Vibe is the exception: it is two teams of two, each player on their own
device, so it cannot be exercised with one phone. Its lobby says so rather than
starting a round that cannot be played. It is there for the same reason the
other games are: it is a game my family plays, and the solo games demonstrate
the app's functionality in full.

Vibe Doodle pictures and guesses are visible only to the players in that private,
code-invited room. There is no public feed, no discovery, no strangers, no
profile, and no way to send a picture outside the room; rooms are deleted within
a day.

The two links at the bottom of the heart panel (top right of every screen) are
the privacy policy and the support page. There is no other link out of the app.

Please write to me from the feedback box in that panel with anything that does
not work — it comes straight to me.
```

---

## One thing to know

### Similar Vibe cannot be reviewed on one device

Not a rejection by itself — six games are fully playable solo — but a reviewer
may ask how Similar Vibe works. Options: leave the review notes as above and
answer if asked; record a short video of a round and put the link in the notes;
or leave it and see. Vibe Doodle is playable alone: draw all fifteen pictures,
then guess them.

---

## Things that are fine now and will not stay fine

Not blockers. Written down so they are decisions rather than surprises later.

- **App Attest is configured but not entitled.** `FirebaseBootstrapper` asks for
  `AppAttestProvider` on a device, which needs the
  `com.apple.developer.devicecheck.appattest-environment` entitlement — and there
  is no entitlements file. Nothing breaks today because App Check is not
  *enforced* on the Realtime Database (checked: an unauthenticated write is
  refused by the rules, not by App Check), so a missing token is advisory. If
  enforcement is ever switched on, shared games would stop working on real
  devices until the entitlement is added and the capability is enabled on the app
  id. Worth doing deliberately, not during a submission.
- **The iPad layout stretches.** It is usable — the games run, the 13" screenshots
  show them filling the screen — but the hub's cards run the full width of an
  iPad rather than sitting in a column, and nothing here has been sized for a
  pointer. Constraining the content width per screen is a real pass, worth doing
  after this ships. Split View is fine as it is: the layout is already built for
  the narrowest iPhone, so a narrow window is just a narrower version of that.
- **There is no way to delete a feedback note** other than by asking. The privacy
  page says it can be removed on request, which is true but manual.

## After it is live

The site now points at the live listing (App Store id **6829241665**):

1. **Done** — `Tools/make_qr.mjs` encodes the App Store URL; Google Play remains a
   placeholder because there is no Android app.
2. **App Store done** — its “Coming soon” pill is a download link. Google Play
   stays “Coming soon”.
3. **Done** — `site/index.html` has a `SoftwareApplication` with `sameAs` pointing
   at the listing.
4. **Done** — the landing page carries `apple-itunes-app` with the app id.
