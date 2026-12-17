# ChatGPT build plan ("Comet Catchers V8", 17 pages): status

The owner's plan (from `BRIEF.md`) lists 83 items. This file tracks which are
built. Item numbers are the plan's.

## Built in version 10 (2026-12-17)

- **36 Safe hatchery:** Stardust capsules are treated as paid random items
  (Stardust can be bought with Robux). They are refused server-side where
  `ArePaidRandomItemsRestricted` is true, and when the lookup fails. The
  Capsules panel points restricted players to the Star Chart instead.
- **37 Actual odds:** already shown before every capsule, computed from the
  same table the roll uses, including luck.
- **38 Guaranteed chart:** marks at 1/3/6/15/35/60 claim one free copy of each
  Starling. Marks come from first clears plus two practice marks per UTC day
  (first replay of Ripple and Spark). They are never sold or converted. A
  test proves six songs plus 54 practice marks over 27 days reach Celestoad
  with no purchase.
- **40–42 Sky songs (core):** six rings plus a post on every island.
  - Songs: Ripple ABC, Spark AEC, Bell ABDE, Mast FABCD, Wake FEDCBA,
    Crossing ADBECFBA, with the plan's unlock order.
  - Only the expected ring advances a song; wrong rings do nothing.
  - Each song draws lines between its rings and plays its notes D4–D5.
  - Each stamp lights two points of a 12-point sky whale above the island.
  - Songs grant no Stardust.
- **44 Starling Index:** every species, seen or not, with owned counts.
  Backfilled from existing collections.
- **54 Save boundaries (partial):** sky state (stamps, marks, practice day,
  chart claims, index) is saved in the profile under the existing session
  lock. Old saves get defaults.
- **55 Instrumentation (partial):** `song_start`, `song_finish` and
  `chart_claim` custom events.
- **28 Comfort (partial):** no full-screen white flash; flashes are tinted and
  capped at 35% opacity.

## Not built yet

- 01–15: the scripted first three minutes (guaranteed hatch scene, melody
  choice, timing safety).
- 16–24 world and art direction: the brass harbor hub, Bellbank and other
  zones, the build kit, thumbnails.
- 25–27: exact catch/hatch/Supernova timings. V8 has its own versions.
- 28: reduced motion and volume sliders.
- 29–35: Starling models. Starlings are still glowing orbs.
- 42a: shared countdown and motif preview.
- 43: zone songs.
- 45–52: daily sheet, seven visits, duets, harbor event, cosmetics, season,
  records.
- 53: rewarded ad tightening.
- 56–58: private gate, cohort scorecard, revenue guardrail. These are owner
  playtest tasks.
- 59–73: full UI redesign (menu, help, map, hatchery, store tabs, settings).
- 74–83: live operations weeks.

Nothing here has been played by a person. A cloud smoke test runs the
modules, world build, song rings, lines and whale in a real Roblox server,
which has no players.

## Version 15 (2026-12-17): levels and the galaxy (owner direction, not from the plan)

- Built: XP and levels 1 to 50 (speed and double jump scale with level), four
  level-gated zones with escalating hazards (sliding and fading platforms, meteors),
  zone comets with higher payouts, repeatable beacons, and the speed-rush streaks
  and FOV. Pacing is pinned by `tests/levels.spec.luau`, and engine geometry by the
  smoke test's "galaxy zones build and can be crossed" check.
- The ChatGPT brief now asks for the detailed design of this direction.

## Version 16 (2026-12-17): Levels open in order (owner direction)

- The owner could not reach any zone: all were gated on XP level 5+. Now six
  courses named Level 1 to Level 6; Level 1 is open from the start and each
  beacon clear opens the next. XP level is renamed **Rank** and only adds speed
  and jump. Every hop is checked jumpable at Rank 1 (unit test and smoke test).
