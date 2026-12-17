# Video teardown prompt (paste into ChatGPT with the video)

How to use it:

1. Open ChatGPT, attach a gameplay video of a trending Roblox game (or paste
   the link if your ChatGPT can open it), and paste everything between the
   two lines below.
2. ChatGPT answers with one JSON block. Save it as a `.json` file.
3. From the repo root run `npm run roblox:video -- path/to/file.json`. It checks
   the teardown and the new concept, runs the originality gate, and says
   PASS or BLOCKED with the reason.

Automatic version: `npm run roblox:video:ai -- <video link or file>`, or run the
"Roblox Video Teardown (AI)" workflow on GitHub with a link. It sends the video
to the model in `OPENAI_VIDEO_MODEL` and checks the reply for you.

Only concepts that pass go on to become a build. A BLOCKED concept usually
needs a new name, new character names or a new description, not a new game.

---------------------------------------------------------------- copy from here

You are a senior Roblox game designer doing competitive research for a studio
that builds **original** games. I have attached a gameplay video of a Roblox
game that is trending right now.

Do two jobs, in order.

## Job 1: Teardown (what the video actually shows)

Watch the whole video. Write down how the game works, with a timestamp
(mm:ss) for every item so a person can check it. Cover:

- **Core loop**: the actions a player repeats, in order, and roughly how many
  seconds one cycle takes.
- **First minute**: what happens in a new player's first 60 seconds, if the
  video shows it.
- **Progression**: what goes up over time (currency, levels, zones, rebirths)
  and what unlocks what.
- **Retention hooks**: reasons to come back (daily rewards, timers, offline
  earnings, limited events, collections to finish).
- **Monetization**: every paid item you see on screen, with its Robux price
  if shown, and which kind it is (VIP, multiplier, luck, random item / egg /
  crate, auto-play, extra slots, currency pack, starter pack, skip, cosmetic,
  server-wide boost, gift, other).
- **Social features**: trading, teams, friends bonuses, leaderboards, showing
  off.
- **Viral moments**: the moments that make people clip and share it, and why.
- **Named content**: the game's own names for its characters, pets, units,
  items, zones and currencies. List them so we can make sure we never reuse
  them.

Rules for Job 1:
- Report only what is on screen or said in the video. Anything you are
  guessing goes in `uncertain`, not in the other lists.
- If the video does not show something, leave that list empty. Do not fill it
  from general knowledge of the game.

## Job 2: Reinvent it as an original game

Design a new game that keeps the **mechanics** that make this one work and
replaces **everything that belongs to its creators**.

Keep (free to use, nobody owns them): the genre, the shape of the core loop,
progression structure, timers and pacing, store structure and price levels,
social mechanics.

Replace completely (copying any of these gets a game taken down):
- The name. It must not sound like the original or share its distinctive
  words.
- The theme and setting. Pick a different world, not a reskin of the same one.
- Every character, pet, unit, item, zone and currency name. None may match or
  closely resemble one from your Named content list.
- The description, written fresh.
- All art, models, sounds and UI. Describe ours; we build them ourselves.

Add one **twist**: a mechanic or combination the original does not have, so
players have a reason to pick ours.

Store rules:
- Prices in Robux, in line with what you saw.
- Any paid random item (egg, crate, capsule, spin) must say in its
  description that the odds are shown before purchase.
- No item that gives one player power over others in combat for money unless
  the genre is cosmetic-only PvP.

## Output

Answer with **one JSON code block and nothing else**, in exactly this shape.
Use `null` for unknown numbers. Timestamps are "mm:ss" strings.

```json
{
  "schemaVersion": 1,
  "source": {
    "gameName": "name of the game in the video",
    "videoUrl": "link if known, else null",
    "observedAt": "YYYY-MM-DD"
  },
  "teardown": {
    "genre": "e.g. Simulation, Tycoon, Tower Defense, Obby, RNG",
    "coreLoop": [{ "step": "", "secondsPerCycle": null, "timestamp": "00:00" }],
    "firstMinute": [{ "event": "", "timestamp": "00:00" }],
    "progression": [{ "system": "", "timestamp": "00:00" }],
    "retentionHooks": [{ "hook": "", "timestamp": "00:00" }],
    "monetization": [{ "item": "", "priceRobux": null, "kind": "", "timestamp": "00:00" }],
    "socialFeatures": [{ "feature": "", "timestamp": "00:00" }],
    "viralMoments": [{ "moment": "", "whyShareable": "", "timestamp": "00:00" }],
    "namedContent": ["their names for characters, pets, items, zones, currencies"],
    "uncertain": ["anything inferred rather than seen"]
  },
  "concept": {
    "identity": { "name": "", "theme": "", "description": "" },
    "twist": "",
    "mechanicsKept": [{ "mechanic": "", "fromTimestamp": "00:00", "howOursDiffers": "" }],
    "coreLoop": ["step 1", "step 2"],
    "firstSession": ["what a new player sees in the first 60 seconds"],
    "namedContent": [{ "name": "", "kind": "character | pet | item | zone | currency" }],
    "store": [{ "name": "", "type": "pass | product", "kind": "", "priceRobux": 0, "description": "" }],
    "liveOps": ["weekly and monthly update plan"],
    "assets": [{ "name": "", "source": "original" }],
    "risks": ["what could stop this from working"]
  }
}
```

---------------------------------------------------------------- copy to here
