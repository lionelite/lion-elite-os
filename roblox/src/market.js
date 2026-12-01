'use strict';

// Genre-level read of the Top Earning chart: where the Robux is, how crowded
// each genre is, whether new games are breaking in, and what the winners in
// each genre charge for. The opportunity score is a ranking aid with every
// component shown, not a forecast.

const { median, PATTERN_IDS } = require('./teardown');

const NEW_GAME_DAYS = 365;

// Score weights. Each component is 0..1 before weighting; the sum is 0..100.
const WEIGHTS = {
  earningPresence: 35, // how many top-earning slots the genre holds
  newcomerShare: 30, // share of those earners under a year old: the door is open
  efficiency: 15, // genre earns more per player than its player count suggests
  openness: 20, // the genre's #1 does not hold most of its players
};

function round(n, places = 2) {
  if (n === null || n === undefined || !Number.isFinite(n)) return null;
  const f = 10 ** places;
  return Math.round(n * f) / f;
}

function groupBy(list, key) {
  const out = new Map();
  for (const item of list) {
    const k = key(item);
    if (!out.has(k)) out.set(k, []);
    out.get(k).push(item);
  }
  return out;
}

function summarizeGenre(genre, games, { totalEarners }) {
  const sorted = [...games].sort((a, b) => a.earningRank - b.earningRank);
  const totalPlaying = games.reduce((s, g) => s + (g.playing || 0), 0);
  const topPlaying = Math.max(...games.map((g) => g.playing || 0));
  const aged = games.filter((g) => g.ageDays !== null);
  const newcomers = aged.filter((g) => g.ageDays < NEW_GAME_DAYS);

  // Pattern adoption: share of the genre's earners that sell each pattern, and
  // the median price they charge for it (across passes; products separately).
  const adoption = {};
  const passPrice = {};
  const productPrice = {};
  for (const id of PATTERN_IDS) {
    const users = games.filter((g) => g.monetization.patterns.includes(id));
    if (!users.length) continue;
    adoption[id] = round(users.length / games.length);
    const pp = median(users.map((g) => g.monetization.passes.patterns.medianPrice[id]));
    const dp = median(users.map((g) => g.monetization.products.patterns.medianPrice[id]));
    if (pp !== null) passPrice[id] = pp;
    if (dp !== null) productPrice[id] = dp;
  }

  return {
    genre,
    earners: games.length,
    bestEarningRank: sorted[0].earningRank,
    leaders: sorted.slice(0, 5).map((g) => ({ name: g.name, earningRank: g.earningRank, playing: g.playing, ageDays: g.ageDays })),
    subgenres: [...groupBy(games, (g) => g.subgenre || 'Unspecified')].map(([name, list]) => ({ name, earners: list.length })).sort((a, b) => b.earners - a.earners),
    totalPlaying,
    leaderPlayingShare: totalPlaying ? round(topPlaying / totalPlaying) : null,
    newcomers: newcomers.length,
    newcomerShare: aged.length ? round(newcomers.length / aged.length) : null,
    newcomerExamples: newcomers.sort((a, b) => a.earningRank - b.earningRank).slice(0, 3).map((g) => ({ name: g.name, earningRank: g.earningRank, ageDays: g.ageDays })),
    medianEfficiency: median(games.map((g) => g.earningEfficiency)),
    medianLikeRatio: median(games.map((g) => g.likeRatio)),
    medianDaysSinceUpdate: median(games.map((g) => g.daysSinceUpdate)),
    medianPassCount: median(games.map((g) => g.monetization.passes.onSaleCount)),
    medianProductCount: median(games.map((g) => g.monetization.products.onSaleCount)),
    medianPassPrice: median(games.map((g) => g.monetization.passes.median)),
    paidRandomShare: round(games.filter((g) => g.monetization.hasPaidRandom).length / games.length),
    patternAdoption: adoption,
    patternPassPrice: passPrice,
    patternProductPrice: productPrice,
    shareOfEarningChart: round(games.length / totalEarners),
  };
}

function scoreGenre(summary, { maxEarners, maxEfficiency }) {
  const components = {
    earningPresence: maxEarners ? summary.earners / maxEarners : 0,
    newcomerShare: summary.newcomerShare ?? 0,
    efficiency: maxEfficiency > 0 ? Math.max(0, summary.medianEfficiency || 0) / maxEfficiency : 0,
    openness: summary.leaderPlayingShare === null ? 0 : 1 - summary.leaderPlayingShare,
  };
  // A one-game genre is a single hit, not a market: its leader always holds
  // 100% and any newcomer reads as a 100% newcomer share. Damp it.
  const sampleFactor = Math.min(1, summary.earners / 3);
  let score = 0;
  for (const [k, w] of Object.entries(WEIGHTS)) score += w * components[k];
  return {
    score: Math.round(score * sampleFactor),
    components: Object.fromEntries(Object.entries(components).map(([k, v]) => [k, round(v)])),
    sampleFactor: round(sampleFactor),
  };
}

/** Summarize and rank every genre on the Top Earning chart. */
function analyzeMarket(teardowns) {
  const byGenre = groupBy(teardowns, (t) => t.genre);
  const summaries = [...byGenre].map(([genre, games]) =>
    summarizeGenre(genre, games, { totalEarners: teardowns.length }),
  );
  const maxEarners = Math.max(...summaries.map((s) => s.earners));
  const maxEfficiency = Math.max(0, ...summaries.map((s) => s.medianEfficiency || 0));
  for (const s of summaries) s.opportunity = scoreGenre(s, { maxEarners, maxEfficiency });
  summaries.sort((a, b) => b.opportunity.score - a.opportunity.score || a.bestEarningRank - b.bestEarningRank);
  return summaries;
}

/** Games earning far above their player count — the stores to study first. */
function monetizationStandouts(teardowns, limit = 10) {
  return [...teardowns]
    .filter((t) => t.earningEfficiency > 0)
    .sort((a, b) => b.earningEfficiency - a.earningEfficiency)
    .slice(0, limit);
}

module.exports = { WEIGHTS, NEW_GAME_DAYS, analyzeMarket, summarizeGenre, scoreGenre, monetizationStandouts };
