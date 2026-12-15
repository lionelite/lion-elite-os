# Roblox money playbook

Research compiled 2026-12-15 from Roblox's official docs (`Roblox/creator-docs`), the
Roblox newsroom and DevForum announcements, and a few third-party guides (marked).
Every number below has a source at the bottom. Re-check before relying on any of
them: Roblox changes these programmes often.

## 1. Where the money comes from

| Lever | How it pays | What it needs |
|---|---|---|
| Game passes / developer products | Robux per sale, cashed out through DevEx | A store players want; prices read live so Roblox can test them |
| DevEx | $0.0038 per Robux earned since 5 Sep 2025 ($0.0035 for older Robux, spent first). $0.0054 per Robux from verified US 18+ spend since 8 Jun 2026 | 30,000 Earned Robux minimum, verified account |
| Creator Rewards (replaced Premium Payouts 24 Jul 2025) | 5 Robux per Active Spender ($9.99+ spent in 60 days) who plays us 10+ min as one of their first 3 games that day | Long first sessions |
| Audience Expansion | 35% of the first $100 a new or returning player spends anywhere on Roblox, if we brought them in by share link, direct link or name search | 100+ average DAU for 60 days; 60-day hold |
| Rewarded video ads | Paid per completed view | 13+, ID-verified with 2FA, public game, 2,000+ monthly visitors, maturity questionnaire |
| Immersive ads | Image, video and portal ads placed in the world; paid on the 25th of the next month | Same ads eligibility |
| Subscriptions | Monthly; 49 Robux minimum; 70% in Robux; local-currency price pays 70% the first month, then 100% | ID or phone verification for local currency |

## 2. How Roblox decides who sees the game

Recommended for You retrieves candidates, then ranks them. Ranking only counts players
who arrived organically from that surface. Signals are per-player averages, so a small
game is not penalised for being small.

Most important:
- **Play-through rate**: impressions that turn into plays. The thumbnail and title do this.
- **First-play bounce at 61–180 seconds** (negative). The first three minutes must hook.
- **Play days per user** at D1, D2–7 and D8–28. Since June 2026 the window is 28 days,
  so long-term retention counts.
- **Playtime per user**, capped at 60 minutes a day.

Also important: days playing with friends, qualified sessions, spend days, Robux per user.

Roblox also says games that "closely resemble existing games" are no longer prioritised.
A clone is penalised by the algorithm as well as being a takedown risk. This is why the
originality gate exists.

Store page rules: a custom thumbnail is required to appear in home recommendations; two
or more thumbnails turn on personalisation (about +8.5% qualified play-through). Use
16:9, 1920×1080, under 3 MB. Titles or descriptions leading with giveaways or free Robux
are deprioritised.

## 3. Pricing

- Regional pricing is on by default for passes. Regional prices are never more than 70%
  below the default and never above it.
- Price optimisation runs Roblox's own price tests. It needs about 60,000 transactions in
  30 days, takes about three weeks, and **only works on prices read through
  `GetProductInfo`**. A price typed into the UI blocks it.
- Players split into "tourists" (want an instant effect) and "locals" (want long-term
  value such as passes). Sell to both.

## 4. Live ops

- Weekly updates are ideal; monthly is the minimum.
- Limited-time items plus trading work well together.
- Share links can carry `LaunchData` (read with `Player:GetJoinData()`) for a join perk,
  which also feeds the 35% Audience Expansion share.
- Chat now requires an age check worldwide and is split by age band. Social features
  should not depend on text chat.

Recent breakouts for reference: Grow a Garden (22.3M concurrent), Steal a Brainrot
(25M+), 99 Nights in the Forest (7M, film deal). Their mechanics are fair game; their
names, characters and art are not.

## 5. Applied to Comet Catchers (done)

- **Live prices.** The UI reads every price through `GetProductInfo`, so price
  optimisation and regional pricing work. A test fails if a hard-coded price returns.
- **Rewarded video.** "2x Stardust for 5 minutes" (developer product `adBoost`): opt-in
  button with clear wording, never a progress gate, 15-minute cooldown, reward granted
  through ProcessReceipt only on completion. A test pins Roblox's rules (not random, not
  currency).
- **Receipt bug fixed.** A receipt arriving before the player's save loaded (as "Join
  with Reward" receipts do) errored. It now returns `NotProcessedYet` and Roblox retries.

Not verified: none of this has run in Studio or a live server. Lune tests, selene and a
Rojo build pass.

## 6. Next, in order of expected money

1. **Thumbnails** (owner): one custom thumbnail now, a second for personalisation.
2. **First 3 minutes**: measure and cut anything before the first catch and first upgrade.
3. **10+ minute first session** for Creator Rewards.
4. **Share-link join perk** via `LaunchData`, for Audience Expansion.
5. **Experience notifications** with the opt-in prompt, for D2–7 and D8–28 return days.
6. **Season pass** as a subscription, for locals.
7. **Weekly limited-time event** with tradeable cosmetics.
8. **Sponsored ads** only after the owner sets a spend cap (third-party guides put plays
   at roughly $0.007–0.019 each).

## 7. Owner actions

- Roblox group, user-owned Open Cloud API key, universe and place ids (for publishing).
- Ads eligibility: ID verification, 2FA, maturity questionnaire; 2,000+ monthly visitors.
- Thumbnails.
- A spend cap before any sponsored ads.
- A Studio playtest.

## Sources

- DevEx: https://en.help.roblox.com/hc/en-us/articles/13061189551124-Developer-Exchange-Help-and-Information-Page
- 18+ DevEx rate: https://about.roblox.com/newsroom/2026/04/roblox-fuels-high-fidelity-games-over-18-players-increases-qualifying-devex-rate-42
- Discovery: https://github.com/Roblox/creator-docs/blob/main/content/en-us/discovery.md
- June 2026 discovery changes: https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox
- 28-day retention: https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575
- Creator Rewards: https://create.roblox.com/docs/en-us/creator-rewards and https://devforum.roblox.com/t/introducing-creator-rewards-earn-more-by-growing-the-community/3777628
- Rewarded video: https://devforum.roblox.com/t/rewarded-video-ads-are-now-available-to-all-ads-eligible-creators/4063278 and https://devforum.roblox.com/t/boost-your-game-earnings-with-rewarded-video-enhancements/4645335
- Ads: https://devforum.roblox.com/t/ads-for-creators-rdc-recap-and-what%E2%80%99s-next/3929106
- Age checks: https://ir.roblox.com/news/news-details/2026/Roblox-Requires-Users-Worldwide-to-Age-Check-to-Access-Chat/default.aspx
- Subscriptions, pricing, monetization: `content/en-us/production/monetization/*` in Roblox/creator-docs
- Third-party (ad costs): https://clipclip.io/guides/roblox-ads-manager, https://metaclip.app/guides/how-much-to-spend-on-roblox-ads
- Breakouts: https://variety.com/2025/awards/news/grow-a-garden-roblox-innovation-awards-2025-winners-1236510387/, https://en.wikipedia.org/wiki/Steal_a_Brainrot
