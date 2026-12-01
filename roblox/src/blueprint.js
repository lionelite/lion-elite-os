'use strict';

// Turn a genre's top earners into a build spec for an ORIGINAL game: the
// proven loop and the proven store structure, priced from what the market
// actually charges, with an identity (name, theme, characters, art) that we
// must supply ourselves. The spec is not buildable until `originality.js`
// passes it — that gate is what keeps "study the winners" from turning into
// "re-upload the winners".

const { PATTERNS } = require('./teardown');

const PATTERN_LABEL = Object.fromEntries(PATTERNS.map((p) => [p.id, p.label]));

// Mechanics are not ownable; these describe genre conventions, not any game.
const CORE_LOOPS = {
  Tycoon: {
    loop: ['Claim a plot', 'Buy droppers/generators that produce currency over time', 'Spend currency on upgrades and new floors', 'Rebirth to reset for a permanent multiplier'],
    systems: ['plot ownership', 'droppers + conveyors', 'upgrade tree', 'rebirth multiplier', 'offline earnings'],
  },
  'Incremental Simulator': {
    loop: ['Click/collect to earn', 'Hatch or buy helpers that multiply earnings', 'Unlock the next zone behind a currency gate', 'Rebirth for a permanent multiplier'],
    systems: ['collect action', 'helper/pet inventory with equip slots', 'zone gates', 'rebirth multiplier', 'leaderboards'],
  },
  'Vehicle Sim': {
    loop: ['Drive and complete jobs/races for cash', 'Buy and customize vehicles', 'Unlock higher-tier vehicles and map areas'],
    systems: ['vehicle chassis', 'job/race missions', 'garage + customization', 'map areas'],
  },
  'Battlegrounds & Fighting': {
    loop: ['Pick a fighter/kit', 'Fight in short PvP rounds', 'Earn currency/XP to unlock new kits and moves'],
    systems: ['combat framework (hitboxes, combos, blocking)', 'kit/character roster', 'matchmaking or open arena', 'progression unlocks'],
  },
  '1 vs All': {
    loop: ['One player is the hunter, the rest survive', 'Short rounds with role rotation', 'Earn currency to unlock skins and perks'],
    systems: ['round manager', 'role assignment', 'map rotation', 'perk/skin unlocks'],
  },
  Escape: {
    loop: ['Survive a threat while completing objectives', 'Escape to win the round', 'Earn currency for items and cosmetics'],
    systems: ['round manager', 'objective system', 'AI threat', 'item unlocks'],
  },
  'Tower Defense': {
    loop: ['Place units along a path', 'Survive escalating waves', 'Earn currency to summon/unlock new units', 'Upgrade units and clear harder modes'],
    systems: ['wave spawner', 'unit placement + upgrade', 'unit roster/summoning', 'difficulty modes'],
  },
  'Action RPG': {
    loop: ['Fight enemies and bosses to level up', 'Collect gear/powers', 'Progress through islands/zones', 'Endgame raids'],
    systems: ['combat + abilities', 'XP/levels', 'gear/power inventory', 'zone progression', 'boss/raid encounters'],
  },
  'Deathmatch Shooter': {
    loop: ['Short PvP matches', 'Earn XP and currency', 'Unlock weapons, skins and finishers'],
    systems: ['gun framework', 'match manager', 'weapon progression', 'cosmetic unlocks'],
  },
  Life: {
    loop: ['Pick a role/home', 'Roleplay with others', 'Customize home, vehicles and avatar'],
    systems: ['housing', 'vehicles', 'roles/jobs', 'avatar customization'],
  },
  'Animal Sim': {
    loop: ['Raise and customize creatures', 'Explore and survive', 'Collect rarer species and cosmetics'],
    systems: ['creature growth', 'customization (fur/markings)', 'roster of species', 'social/pack play'],
  },
  Sports: {
    loop: ['Play short competitive matches', 'Improve stats and skills', 'Unlock styles and cosmetics'],
    systems: ['ball/physics framework', 'match manager', 'stat progression', 'cosmetic unlocks'],
  },
};

// Developer products are repeatable purchases; a one-time unlock (VIP, an
// extra slot) sold as one would be bought once and never again, or worse,
// bought twice by mistake. Only these patterns are offered as products.
const REPEATABLE = new Set(['currency_pack', 'paid_random', 'skip', 'luck', 'multiplier', 'server', 'perk']);

// Patterns that describe how something is sold rather than what is sold.
const NOT_A_PASS = new Set(['currency_pack', 'gift']);

const GENERIC_LOOP = {
  loop: ['Core action that earns currency', 'Spend currency on progression', 'Unlock new content behind progression gates', 'Reset or prestige for a permanent bonus'],
  systems: ['core action', 'currency + shop', 'progression gates', 'prestige/rebirth'],
};

// Systems every live Roblox game needs regardless of genre.
const BASE_SYSTEMS = ['DataStore save/load with session locking', 'leaderstats', 'shop UI wired to MarketplaceService', 'receipt processing (ProcessReceipt) that is idempotent', 'daily reward / login streak', 'analytics events'];

/** Round to a price that reads like a Roblox store price (…9 / …49 / …99). */
function storePrice(n) {
  if (!n || n <= 0) return null;
  if (n < 50) return Math.max(5, Math.round(n / 5) * 5 - 1);
  if (n < 200) return Math.round(n / 10) * 10 - 1;
  if (n < 1000) return Math.round(n / 50) * 50 - 1;
  return Math.round(n / 100) * 100 - 1;
}

function pickLoop(summary) {
  for (const sub of summary.subgenres || []) if (CORE_LOOPS[sub.name]) return { basis: sub.name, ...CORE_LOOPS[sub.name] };
  return { basis: 'generic', ...GENERIC_LOOP };
}

/**
 * @param {object} summary     one genre from analyzeMarket()
 * @param {object} [opts]
 * @param {number} [opts.minAdoption=0.4]  sell a pattern only if this share of the genre's earners do
 */
function buildBlueprint(summary, { minAdoption = 0.4, maxPasses = 8, maxProducts = 6 } = {}) {
  const loop = pickLoop(summary);

  const passes = Object.entries(summary.patternAdoption)
    .filter(([id, share]) => share >= minAdoption && summary.patternPassPrice[id] && !NOT_A_PASS.has(id))
    .sort((a, b) => b[1] - a[1])
    .slice(0, maxPasses)
    .map(([id, share]) => ({
      pattern: id,
      label: PATTERN_LABEL[id] || id,
      adoption: share,
      marketMedianPrice: summary.patternPassPrice[id],
      suggestedPrice: storePrice(summary.patternPassPrice[id]),
    }));

  const products = Object.entries(summary.patternAdoption)
    .filter(([id, share]) => share >= minAdoption && summary.patternProductPrice[id] && REPEATABLE.has(id))
    .sort((a, b) => b[1] - a[1])
    .slice(0, maxProducts)
    .map(([id, share]) => ({
      pattern: id,
      label: PATTERN_LABEL[id] || id,
      adoption: share,
      marketMedianPrice: summary.patternProductPrice[id],
      suggestedPrice: storePrice(summary.patternProductPrice[id]),
    }));

  const packAnchor = summary.patternProductPrice.currency_pack;
  const currencyLadder = packAnchor
    ? [0.2, 0.5, 1, 2.5, 5].map((m) => storePrice(packAnchor * m)).filter((v, i, a) => v && a.indexOf(v) === i)
    : [];

  const sellsPaidRandom = (summary.patternAdoption.paid_random || 0) >= minAdoption;
  const compliance = [
    'Complete the Experience Guidelines questionnaire honestly so the maturity label matches the content.',
    'No off-platform payment links or off-platform trading; all purchases go through MarketplaceService.',
    'Every purchase grants exactly what its name and description say; no hidden timers or bait pricing.',
  ];
  if (sellsPaidRandom) {
    compliance.unshift(
      'Paid random items (eggs, crates, spins) MUST show the odds of every reward before purchase (Roblox paid random items policy).',
      'Check PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted per player and disable Robux-for-chance purchases where it is true.',
    );
  }

  return {
    genre: summary.genre,
    loopBasis: loop.basis,
    why: {
      opportunityScore: summary.opportunity.score,
      components: summary.opportunity.components,
      earnersOnChart: summary.earners,
      bestEarningRank: summary.bestEarningRank,
      newcomerShare: summary.newcomerShare,
      newcomerExamples: summary.newcomerExamples,
    },
    // Studied for mechanics and pricing structure only. Their names, maps,
    // characters, art, audio and code are theirs and do not enter our build.
    studiedGames: summary.leaders.map((l) => l.name),
    coreLoop: loop.loop,
    systems: [...loop.systems, ...BASE_SYSTEMS],
    store: {
      gamePasses: passes,
      developerProducts: products,
      currencyLadder,
      note: 'Prices are the median the genre\'s top earners charge for the same kind of item, rounded to a store price. They are a starting point for A/B testing, not a forecast.',
    },
    liveOps: {
      updateEveryDays: Math.max(3, summary.medianDaysSinceUpdate ?? 7),
      basis: `Median top earner in this genre last published ${summary.medianDaysSinceUpdate ?? '?'} days before the scan (Roblox's "updated" stamp moves on every publish, so this is a floor on cadence, not a content-update count).`,
    },
    compliance,
    // Must be filled with our own work before anything is built.
    identity: { name: null, theme: null, description: null },
    namedContent: [],
    assets: [],
  };
}

module.exports = { buildBlueprint, storePrice, CORE_LOOPS, BASE_SYSTEMS, REPEATABLE, NOT_A_PASS };
