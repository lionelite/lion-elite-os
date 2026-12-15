# Roblox market intelligence

Finds where the Robux is on Roblox and turns it into a build spec for an
**original** game on a proven structure.

```
public charts ──► teardown of every top earner's store ──► genre ranking ──► blueprint ──► originality gate ──► build
 (scan)            (teardown.js)                            (market.js)      (blueprint.js)  (originality.js)
```

## Run it

```bash
npm run roblox:scan                                  # live scan → roblox/output/{snapshots,reports,blueprints}/
npm run roblox:scan -- --top 150 --device high_end_phone --country us
npm run roblox:report                                # re-render from the latest snapshot, offline
npm run roblox:blueprint -- --genre "Simulation"     # blueprint JSON for one genre
npm run roblox:check -- my-game.json                 # originality gate; exit 1 if blocked
```

In the dev sandbox, Node's `fetch` needs `NODE_USE_ENV_PROXY=1` to use the
proxy. The GitHub runner needs nothing. `.github/workflows/roblox-market.yml`
scans daily and commits to the `automation/roblox-market` branch.

## Data sources (all public, unauthenticated, read-only)

| What | Endpoint |
|---|---|
| Top Earning / Top Playing / Trending / Up-and-Coming charts | `apis.roblox.com/explore-api/v1/get-sort-content` |
| Genre, subgenre, visits, favorites, created/updated | `games.roblox.com/v1/games` |
| Every game pass, priced | `apis.roblox.com/game-passes/v1/universes/{id}/game-passes` |
| Developer products, priced (first 250) | `apis.roblox.com/developer-products/v2/universes/{id}/developerproducts` |

**Top Earning** is Roblox's own ranking by Robux spent in the last 7 days.
Roblox publishes no revenue per game, so this system reports **ranks and
store prices, never estimated Robux totals**. Any such number would be invented.

## What the report gives you

- The top earners with their genre, players, like %, age, update recency, and
  full store (pass count, price range, what the store leans on).
- **Earn vs players:** rank by players minus rank by Robux. A high positive
  number means the game earns far more per player than its neighbours. Study
  those stores first.
- **Genre opportunity score** (0–100, components shown):
  35 × top-earner slots held + 30 × share of those earners under a year old
  (can a new game break in?) + 15 × earn-vs-players + 20 × how little of the
  genre's players its #1 holds. Damped for genres with fewer than 3 earners.
- Per genre: which store patterns the winners sell, and the median price they
  charge for each.
- **Blueprints** for the top genres: core loop, systems to build, a launch
  store priced at market medians (≤8 passes, ≤6 repeatable developer
  products, a currency ladder), a live-ops cadence, and compliance
  requirements.

## The originality gate

Mechanics, genres and store structures can't be owned. Another game's name,
description, characters and assets can, and a game carrying them gets DMCA'd
or moderated off, taking the group's earnings with it. A blueprint ships with
`identity: {name, theme, description}` set to `null`, and `roblox:check`
blocks it until all of the following hold:

| Block | Trigger |
|---|---|
| `IDENTITY_MISSING` | name, theme or description empty |
| `NAME_TOO_SIMILAR` | name is ≥80% similar (edit distance) or ≥60% token overlap with any scanned game, after stripping emoji and `[UPD]` tags |
| `DESCRIPTION_COPIED` | ≥50% token overlap with a scanned game's description |
| `NAMED_CONTENT_REUSED` | a character/pet/item name we sell matches one a scanned game sells (store conventions like "VIP" or "2x Coins" are exempt) |
| `ASSET_PROVENANCE` | an asset not marked `original`, `licensed` (with `licenceRef`), or `roblox-creator-store` |

A name sharing a distinctive (non-genre) word with a top game is a warning
for a human to judge, not a block.

## Video teardowns (ChatGPT or any video-capable model)

Charts show what earns; a gameplay video shows *how*. `video-teardown/PROMPT.md`
is a prompt to paste into ChatGPT with a video of a trending game. It asks for
a timestamped teardown (core loop, first minute, progression, store, viral
moments, the game's own names) and an **original** concept on the same
mechanics, as one JSON block. Then:

```bash
npm run roblox:video -- reply.json     # PASS / BLOCKED, with reasons
```

It refuses a teardown whose observations lack timestamps, and blocks a concept
that reuses the video's names (in item names *or* anywhere in our copy), reads
like the source or a top earner, has no twist, sells a random item without odds
disclosure, or has undeclared assets. The video's game is compared directly, so
a game too new for the Top Earning chart is still covered. A passing concept is
saved to `roblox/output/video-concepts/`. `video-teardown/example-reply.json`
shows the format.

## Limits worth knowing

- Store patterns come from keyword matching. About 70% of passes and 75% of
  products match a pattern. The rest is named content (a character, pet or
  vehicle sold by its own name), reported as such rather than guessed.
- `updated` is Roblox's last-publish stamp. Top earners publish almost daily,
  so it shows they are actively maintained, not how often content ships.
- Chart order depends on the device/country filter. The default is `all`/`all`.
- Age comes from the universe's creation date, which can predate a relaunch.

## Games

| Game | Genre (blueprint) | Status |
|---|---|---|
| [`games/comet-catchers`](games/comet-catchers/README.md) | Simulation / Tycoon (2026-12-01) | Built, with tests passing (Lune), place file building (Rojo), lint clean (selene) and the originality gate passed. Not yet playtested in Studio or published. |

`.github/workflows/roblox-game.yml` lints, tests, builds the place file
(uploaded as an artifact) and re-runs the originality gate against a live scan
on every change under `roblox/games/`.

## Not built yet

Publishing is built (`npm run roblox:publish`, see the
[game README](games/comet-catchers/README.md#publishing)) but has never run
against Roblox: it waits on the owner's experience and API key. Not built:
asset upload for the thumbnail and
icon, and the live-ops metrics loop that reads the game's own analytics. Ad
spend on Roblox sponsored experiences is paid media and needs an owner-set
cap first.
