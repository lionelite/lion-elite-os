# Comet Catchers

The first game from the Roblox pipeline: an **original** tycoon/collector
built on the structure the 2026-12-01 market scan found winning in
Simulation, the top-scoring genre. It holds 30 of the top 100 earning slots,
63% of those games are under a year old, and the youngest breakouts
("Steal An Egg", 128 days; "Throw Food For Animals", 73 days) share a
collect-creatures-that-earn loop.

**Loop:** claim a floating observatory island → comets crash onto it every 4 s (golden ones pay 5x, back-to-back catches build a combo up to +100%)
→ catch them for Stardust (4% carry a Starling, 12% on golden ones) → your best Starlings sit on
pedestals and earn every second → upgrade the observatory, open Star Capsules →
**Supernova** (rebirth): Stardust and observatory reset, Starlings stay, and
income gets a permanent ×1.5 per Supernova plus an extra pedestal.

Identity, creatures (Glimmer, Driftwing, Nebulynx, Auroraptor, Quasarkoi,
Celestoad), and every asset are our own. The world and UI are built at runtime
from Roblox primitives, so nothing is uploaded or borrowed. `blueprint.json`
passes `npm run roblox:check` against the live top 100, and the CI workflow
re-checks it on every change.

## First-launch design audit (2026-12-01)

Scored against the Roblox game-design checklist (0–2 per item). Fixed before
launch:

| Item | Was | Fix |
|---|---|---|
| Reward in the first 60 s | 1 | A **welcome comet** (bigger, blue) lands 3 s after a new player's first spawn, carrying a Driftwing (5x the starting Glimmer). |
| "Something happened" moments | 1 | A **Starling reveal card** that scales up, takes the rarity's colour, and holds longer for rarer Starlings. Reveals queue rather than overlap. |
| Juice on every action | 1 | **Floating "+N"** at the spot each comet is caught, rising and fading over 1 s. |
| Progress always visible | 1 | A **Supernova progress bar** in the HUD with exact counts ("Supernova 23.4K / 600K"). |
| Friends make it better | 0 | **+10% Stardust per friend in the server** (cap +30%), announced to both sides. |
| Mobile-first UI | 1 | The bottom bar scales to ≤55% of screen width, clear of the thumbstick and jump zones. |
| Onboarding funnel tracked | 1 | Seven funnel steps (`Config.FTUE_STEPS`), each logged once per player. |

Still open: no sound (Roblox audio needs asset ids, and every asset here is
built in code; add Roblox-owned or licensed sounds with recorded provenance),
no season pass yet, and no zones (one island tier is enough for a first
launch).

## Live-ops plan

Gaps of 4–6 weeks without an update start a player-count decline, so the
cadence is planned before launch:

| When | What |
|---|---|
| Weekly | Balance patch from the funnel and economy events; one new cosmetic. |
| Every 2 weeks | A limited-time comet type (e.g. a holiday comet with its own Starling), announced in-game. |
| Every 2–3 months | A new island tier (zone) with a new capsule and a Starling rarity above Mythic. |
| Once retention holds | Trading, then a season pass (free track for all, premium a superset). |

## Layout

```
default.project.json        Rojo project → CometCatchers.rbxlx
src/shared/                 pure logic, no Roblox APIs (runs in Studio and under Lune)
  Config.luau               every tunable: economy, species, capsules, store
  Economy.luau              income, upgrades, Supernova, offline, daily, packs
  Capsules.luau             odds + roll from one function (displayed odds = real odds)
  Receipts.luau             idempotent developer-product receipts
  SessionLock.luau          DataStore session lock transforms
  Format.luau               1.23K / 4.56B, durations
src/server/                 Script + services
  DataService.luau          load/autosave/release via UpdateAsync + session lock
  PurchaseService.luau      passes, products, ProcessReceipt, PolicyService gate
  WorldService.luau         hub, 6 islands, pedestals, comets (Part primitives)
  GameService.luau          sessions, income tick, comets, validated client actions
src/client/init.client.luau HUD, capsule odds, store, Supernova, daily (UI in code)
tests/                      Lune: economy, capsules, receipts, session lock, config, pacing sim
selene.toml, roblox_lite.yml  lint config (see "Lint" below)
tools/sweep.luau            economy parameter sweep against the pacing sim
blueprint.json              market blueprint + our identity, checked by the originality gate
```

## Run it

```bash
lune run tests/run                                     # 41 headless tests, ~4 s
rojo build default.project.json -o CometCatchers.rbxlx # place file, open in Studio
rojo serve                                             # live-sync into Studio while editing
lune run tools/sweep                                   # try economy settings
npm run roblox:check -- roblox/games/comet-catchers/blueprint.json   # from repo root
```

Tooling is built from crates.io: `cargo install --locked lune rojo selene`.
CI pins Lune 0.11.2, Rojo 7.7.1 and selene 0.33.0 (`.github/workflows/roblox-game.yml`).

**Lint:** `selene src tests tools`. It uses `roblox_lite.yml` (Luau plus the
Roblox globals), not selene's full `roblox` std. The full std is generated
from an API dump that selene downloads itself, and its HTTP client can't do
that through the dev sandbox proxy. The lite std catches undefined or
misspelled globals, unused and shadowed variables, and Luau errors. It does
not catch misuse of individual engine members (a wrong property name on an
Instance). Studio's type checker and a playtest cover that.

## Store (prices from the market blueprint)

| Game pass | R$ | | Developer product | R$ |
|---|---|---|---|---|
| VIP (+20%, 75% offline) | 249 | | Stardust: 10 min / 30 min / 75 min / 4 h / 10 h of income | 69 / 179 / 349 / 899 / 1,799 |
| 2x Stardust | 249 | | Comet Core Capsule (paid random, odds shown) | 249 |
| +3 Pedestals | 299 | | 2x Luck, 15 min | 249 |
| Comet Magnet | 189 | | 2x Stardust, 30 min | 189 |
| Lucky Telescope (1.5x luck) | 399 | | Meteor Shower (2x for the whole server, 10 min) | 199 |
| Aurora Trail | 139 | | Instant 10-comet shower | 99 |
| Starter Pack | 199 | | | |
| Comet Shower Button | 99 | | | |

Stardust packs pay a *duration of your current income* (with a floor), so they
stay worth buying after every Supernova, and bigger packs give more per Robux
(pinned by `config.spec`).

## Pacing (measured, not guessed)

`tests/balance.spec` plays the real economy code second by second as a greedy
player (80% of comets caught, best income-per-Stardust purchase each time):

| | Median over 7 seeds |
|---|---|
| First Supernova, free | 12.8 min |
| First Supernova, with 2x Stardust | 7.6 min |
| Second Supernova, free | +72.6 min |

The first version used a 25,000 base and 3x growth. That let the second
Supernova arrive minutes after the first, because Starlings survive a
Supernova and income snowballs. `tools/sweep` chose 600,000 base and 20x
growth. The spec fails if pacing leaves its targets.

## Safety rules enforced in code

- **Paid random items:** odds come from the same function as the roll and are
  shown before every capsule purchase. The Comet Core Capsule and Stardust
  packs are refused wherever `PolicyService` reports
  `ArePaidRandomItemsRestricted`, and a failed policy lookup counts as
  restricted. Robux is never taken for a Starling when the collection is full.
- **Receipts:** granted once per `PurchaseId`, recorded in the profile in the
  same write, and `PurchaseGranted` returned only after a durable save. A
  failed save rolls the grant back.
- **Saves:** only `UpdateAsync` through the session lock. A server that lost
  the lock drops its copy instead of overwriting. A player who leaves while
  loading releases the lock at once.
- **Nothing is sold before it exists:** pass and product ids are `0` until
  created on Roblox, and an id of `0` is never prompted.
- **Server authority:** the client only requests. Actions are validated and
  rate-limited (8 per second).

## Not done yet

- **Studio playtest.** Studio runs on Windows/macOS only, so the server and
  client scripts have not been executed. The pure logic is tested under
  Lune, the place assembles under Rojo, and selene lints the Roblox code.
  None of that replaces a 2-player playtest in Studio. Specifically
  unverified: comet tweens and touch collection, the reveal card and floating
  numbers, DataStore and MarketplaceService calls, and the friends bonus,
  which needs two accounts that are friends.
- **Publishing: built, never run against Roblox.** See "Publishing" below.
  Needs the owner's setup first, and the maturity questionnaire is completed
  by hand on the Creator Dashboard.
- **Thumbnail and icon.** Must be made by us (or generated and owned by us)
  and uploaded through the moderated asset API.
- **Sponsored ads.** Paid media, needs an owner-set spend cap first.

## Publishing

`npm run roblox:publish` (from the repo root) and the manual
`.github/workflows/roblox-publish.yml` release the game through Open Cloud:

| Step | Command | What it does |
|---|---|---|
| Plan | `plan` | Compares `Config.PASSES`/`Config.PRODUCTS` with the live store. Without a key it just lists what the game sells. |
| Store | `sync-store --yes` | Creates the passes and products that are missing (matched by listing name, so a re-run creates nothing), then writes their live ids to `src/shared/StoreIds.luau`. It never edits a live item: price or description drift is reported for you to fix on the dashboard. |
| Save | `upload --file place.rbxlx` | Uploads a new place version **without publishing it**. |
| Smoke | `smoke --version N` | Runs `tools/cloud-smoke.luau` in a real Roblox server against that version: every module loads, the world builds, and each live id has the config price and is for sale. |
| Publish | `upload --publish --file place.rbxlx` | Publishes. Refused if any store item is not live. |

The workflow runs plan, or store → build → save → smoke, and publishes only
after the smoke test passes. It never runs on a schedule.

**Owner setup, once:**

1. Create the experience on the Creator Dashboard (in the business's Roblox
   group), then note its **universe id** and **start place id**.
2. Create an Open Cloud API key **under your own user account** (Roblox does
   not let group-owned keys publish), restricted to that experience, with:
   `universe:publish`, `universe-places:write`, `game-pass:read` + `write`,
   `developer-product:read` + `write`, and
   `universe.place.luau-execution-session:write`.
3. In GitHub → Settings → Secrets and variables → Actions: secret
   `ROBLOX_OPEN_CLOUD_API_KEY`; variables `ROBLOX_UNIVERSE_ID` and
   `ROBLOX_PLACE_ID`. Optionally require your approval on the
   `roblox-publish` environment.
4. Run the workflow with `plan`, then `save`, then `publish`.

`StoreIds.luau` is committed empty on purpose: ids belong to one experience,
and a missing id means "not on sale", which the game refuses to prompt.

## Music

`music/compose.py` composes and synthesizes the theme, "Starlight Run", from
code (numpy only, no samples). It is calm 90 BPM major-key "chill space",
an 85 s seamless loop, written for a game people play to unwind.
`python3 music/compose.py out.wav`, encode with
`ffmpeg -i out.wav -c:a libvorbis -q:a 6 out.ogg`, upload it as an Audio asset,
and put the id in `Config.MUSIC.theme`. With the id at 0 the game plays no
music and hides the Music button.
