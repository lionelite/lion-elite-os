'use strict';

// Teardown of one game from public data: what it is, how it is doing, and
// exactly how it charges. Everything here is derived from fields Roblox shows
// a logged-out visitor; nothing is estimated except where a field says so.

const DAY_MS = 24 * 60 * 60 * 1000;

// Monetization patterns, matched against pass/product names and descriptions.
// Order does not matter; one item can carry several patterns (a "VIP + 2x
// Coins" pass is both). Keep the regexes conservative: an unmatched item is
// reported as `other`, which is honest, while a wrong match corrupts the
// genre-level pattern shares the blueprint prices from.
const PATTERNS = [
  { id: 'vip', label: 'VIP / premium tier', re: /\bvip\b|\bpremium\b|\bmvp\b|\belite\b/i },
  { id: 'multiplier', label: 'Currency/XP multiplier (2x, 3x…)', re: /\b[2-9]x\b|\bx[2-9]\b|\bdouble\b|\btriple\b|multiplier/i },
  { id: 'luck', label: 'Luck boost', re: /\bluck|\blucky\b/i },
  { id: 'paid_random', label: 'Paid random item (egg, crate, spin, roll)', re: /\begg|\bcrate|\bspin|\broll(s|ing)?\b|\bgacha|\bloot ?box|\bmystery|\bcase\b|\bsummon|\bpack opening|\breroll/i },
  { id: 'auto', label: 'Automation (auto-farm, auto-collect…)', re: /\bauto[- ]?|\bidle\b|\boffline/i },
  { id: 'capacity', label: 'Extra slots / storage / backpack', re: /\bslot|\bstorage|\bbackpack|\binventory|\bcapacity|\bequip|\bextra\b|\bmore pets\b|\bbigger\b|\bincreased\b|\blimit\b|\bspace\b|\bsaves?\b|\bloadouts?\b|\bunits\b/i },
  { id: 'convenience', label: 'Convenience (do-it-anywhere, locators, helpers)', re: /anywhere\b|\blocator|\bhelper|\beasy\b|\balways-?stocked|\bfinder|\bnotif/i },
  { id: 'speed', label: 'Speed / movement', re: /\bspeed|\bfast(er)?\b|\bsprint|\bwalk ?speed|\bfly\b|\bflight|\bjump/i },
  { id: 'teleport', label: 'Teleport / map access', re: /\bteleport|\btp\b|\bportal|\bzone|\bworld\b|\barea\b|\bisland/i },
  // "5000 Ornaments", "+70 Season Pass Levels", "Gems (HUGE) [+2,000]": a
  // number in front of (or bracketed after) a noun is a quantity pack.
  { id: 'currency_pack', label: 'Currency / quantity pack', re: /^\W*\+?\d[\d,.]*\s*k?\s+\p{L}|\[\+?\d[\d,.]*\]|\b\d[\d,.]*\s*k?\s*(coins?|cash|gems?|bucks|money|gold|diamonds?|tokens?|beli|credits?|crystals?|points?|tickets?)\b|\b(coins?|cash|gems?|bucks|money|gold|diamonds?|tokens?|credits?)\s*(pack|bundle)|\(huge\)/iu },
  { id: 'starter', label: 'Starter / bundle pack', re: /\bstarter|\bbundle|\bbeginner|\bnewbie|\bmillionaire pack|\bultimate pack/i },
  { id: 'battle_pass', label: 'Battle pass / season pass', re: /\bbattle ?pass|\bseason (pass|\d)|\bchapter \d|\bpass levels\b|\bleagues?\b/i },
  { id: 'content_unlock', label: 'Content unlock (vehicles, homes, characters, DLC)', re: /\bdlc\b|\bchars?\b|\bcharacters?\b|\bvehicles?\b|\bcars?\b|\btruck|\bsupercar|\byacht|\bboat\b|\bbike\b|\bmotorcycles?\b|\bquads?\b|\bjet\b|\bufo\b|\btank\b|\bcruiser\b|\btrailers?\b|\bhorse\b|\bestates?\b|\bpack\b|\bgamepass\b|\bhouse\b|\bmansion|\bpenthouse|\bfloors?\b|\bprivate gym|\bpets?\b/i },
  { id: 'admin', label: 'Admin powers / commands', re: /\badmin|\bcommands?\b|\bpanel\b/i },
  { id: 'early_access', label: 'Early access / beta', re: /\bearly access|\bbeta\b|\bpre-?release/i },
  { id: 'social', label: 'Status & social (clans, donations, name/privacy)', re: /\bclan|\bcrew\b|\bdonat|\bsupport the|\bname choice|\bhide (overall|reputation)|\bleaderboard|\bpriority\b/i },
  { id: 'perk', label: 'Gameplay perk (infinite stamina, radar, guaranteed…)', re: /\binfinite|\bunlimited|\bstamina|\bhealth\b|\bshield|\bradar|\bguaranteed|\bstrong back|\bregen|\bdamage|\bweight|\bmagnet|\bslower .*drain/i },
  { id: 'cosmetic', label: 'Cosmetic (skin, trail, aura, outfit, sound)', re: /\bskin|trail\b|aura\b|\btitle\b|\btag\b|\bemote|\beffect|\bcosmetic|\bcolou?r|\bglow|\bnametag|\brainbow|\boutfit|\bhat\b|\bset\b|\bresize|\bpaint|\bcustomi[sz]|\blights?\b|\bsound\b|\btheme\b|\bboombox|\bmusic|\baccessor|\bfur\b|\bmarkings|\bmask\b|\bsuit\b|\bdrip\b|\bclothing|\bface\b/i },
  { id: 'skip', label: 'Skip / instant / revive', re: /\bskip|\binstant|\brevive|\bsecond chance|\bextra life|\brespawn|\bfinish\b|\brefresh/i },
  { id: 'server', label: 'Server-wide boost / private server perk', re: /\bserver|\bglobal\b|\beveryone\b/i },
  { id: 'gift', label: 'Gifting', re: /\bgift/i },
  { id: 'weapon_power', label: 'Power item (weapon, tool, ability)', re: /\bsword|\bgun\b|\bweapon|\bblade|\bability|\bpower\b|\bgear\b|\btool\b|\bfruit|\bstyle\b|\bclass\b|\bkit\b|\bpistol|\bsniper|\brifle|\bknife|\bmortar|\bturret|\bmolotov|\bcrowbar|\bgrenade|\bthrowables?\b|\bdaggers?\b/i },
];

const PATTERN_IDS = PATTERNS.map((p) => p.id);

function classifyItem(item) {
  const text = `${item.name || ''} ${item.description || ''}`;
  const hits = PATTERNS.filter((p) => p.re.test(text)).map((p) => p.id);
  return hits.length ? hits : ['other'];
}

// `other` is what no keyword catches: almost always named content (a character,
// pet, vehicle model or item called by its own name). Reported, never guessed.
const OTHER_LABEL = 'Named content (characters, pets, items sold by name)';


function median(values) {
  const v = values.filter((x) => typeof x === 'number' && Number.isFinite(x)).sort((a, b) => a - b);
  if (!v.length) return null;
  const mid = Math.floor(v.length / 2);
  return v.length % 2 ? v[mid] : Math.round((v[mid - 1] + v[mid]) / 2);
}

function priceStats(items) {
  const prices = items.filter((i) => i.isForSale && typeof i.price === 'number' && i.price > 0).map((i) => i.price);
  if (!prices.length) return { count: 0, min: null, median: null, max: null, ladder: {} };
  const ladder = { under100: 0, '100to499': 0, '500to999': 0, '1000plus': 0 };
  for (const p of prices) {
    if (p < 100) ladder.under100 += 1;
    else if (p < 500) ladder['100to499'] += 1;
    else if (p < 1000) ladder['500to999'] += 1;
    else ladder['1000plus'] += 1;
  }
  return { count: prices.length, min: Math.min(...prices), median: median(prices), max: Math.max(...prices), ladder };
}

function patternSummary(items) {
  const counts = {};
  const prices = {};
  for (const item of items) {
    if (!item.isForSale) continue;
    for (const id of classifyItem(item)) {
      counts[id] = (counts[id] || 0) + 1;
      if (typeof item.price === 'number' && item.price > 0) (prices[id] ||= []).push(item.price);
    }
  }
  const medianPrice = {};
  for (const [id, list] of Object.entries(prices)) medianPrice[id] = median(list);
  return { counts, medianPrice };
}

/**
 * Build the teardown for one game.
 *
 * @param {object} input
 * @param {object} input.chart       entry from the top-earning chart (rank, playerCount, votes)
 * @param {object} [input.details]   games.roblox.com details for the universe
 * @param {Array}  [input.passes]    game passes
 * @param {Array}  [input.products]  developer products
 * @param {object} [input.ranks]     { 'top-playing-now': 3, ... } — position on other charts
 * @param {Date}   [input.now]
 */
function buildTeardown({ chart, details = null, passes = [], products = [], ranks = {}, now = new Date(), catalogComplete = true }) {
  const up = chart.upVotes || 0;
  const down = chart.downVotes || 0;
  const created = details?.created ? new Date(details.created) : null;
  const updated = details?.updated ? new Date(details.updated) : null;

  const onSale = (list) => list.filter((i) => i.isForSale);
  const passStats = priceStats(passes);
  const productStats = priceStats(products);
  const passPatterns = patternSummary(passes);
  const productPatterns = patternSummary(products);

  const allPatterns = new Set([
    ...Object.keys(passPatterns.counts),
    ...Object.keys(productPatterns.counts),
  ]);
  allPatterns.delete('other');

  return {
    universeId: chart.universeId,
    rootPlaceId: chart.rootPlaceId,
    name: chart.name,
    // Kept (truncated) so the originality gate can catch a lifted description.
    description: details?.description ? String(details.description).slice(0, 600) : null,
    url: chart.rootPlaceId ? `https://www.roblox.com/games/${chart.rootPlaceId}` : null,
    creator: details?.creator ? { name: details.creator.name, type: details.creator.type, verified: Boolean(details.creator.hasVerifiedBadge) } : null,
    earningRank: chart.rank,
    otherRanks: ranks,
    genre: details?.genre_l1 || chart.genreL1 || 'Unknown',
    subgenre: details?.genre_l2 || null,
    contentMaturity: chart.contentMaturity,
    playing: chart.playerCount ?? details?.playing ?? null,
    visits: details?.visits ?? null,
    favorites: details?.favoritedCount ?? null,
    maxPlayers: details?.maxPlayers ?? null,
    likeRatio: up + down > 0 ? Math.round((up / (up + down)) * 1000) / 10 : null,
    ageDays: created ? Math.floor((now - created) / DAY_MS) : null,
    daysSinceUpdate: updated ? Math.floor((now - updated) / DAY_MS) : null,
    created: details?.created || null,
    updated: details?.updated || null,
    isSponsored: Boolean(chart.isSponsored),
    monetization: {
      catalogComplete,
      passes: { ...passStats, onSaleCount: onSale(passes).length, patterns: passPatterns },
      products: { ...productStats, onSaleCount: onSale(products).length, patterns: productPatterns },
      patterns: [...allPatterns].sort(),
      hasPaidRandom: allPatterns.has('paid_random'),
      // Named items, kept so a human can read the actual store, priced.
      passList: onSale(passes)
        .map((p) => ({ name: p.name, price: p.price, patterns: classifyItem(p) }))
        .sort((a, b) => (b.price || 0) - (a.price || 0)),
      productSample: onSale(products)
        .map((p) => ({ name: p.name, price: p.price, patterns: classifyItem(p) }))
        .sort((a, b) => (b.price || 0) - (a.price || 0))
        .slice(0, 25),
    },
  };
}

/**
 * Earning efficiency: how much higher a game ranks on Robux spent than on
 * concurrent players, within the same chart. Positive means it earns more
 * per player than its neighbours — the monetization worth studying hardest.
 * A rank difference, not a revenue figure: Roblox publishes no revenue.
 */
function addEarningEfficiency(teardowns) {
  const byPlaying = [...teardowns].sort((a, b) => (b.playing || 0) - (a.playing || 0));
  const playingRank = new Map(byPlaying.map((t, i) => [t.universeId, i + 1]));
  for (const t of teardowns) {
    t.playingRankWithinEarners = playingRank.get(t.universeId);
    t.earningEfficiency = t.playingRankWithinEarners - t.earningRank;
  }
  return teardowns;
}

module.exports = {
  PATTERNS,
  PATTERN_IDS,
  OTHER_LABEL,
  classifyItem,
  median,
  priceStats,
  patternSummary,
  buildTeardown,
  addEarningEfficiency,
};
