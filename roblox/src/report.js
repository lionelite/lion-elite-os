'use strict';

// Markdown report from a snapshot. Every number shown is either a public
// Roblox field or arithmetic on public fields; the "Method & limits" section
// says which, so nobody mistakes a rank for a revenue figure.

const { PATTERNS, OTHER_LABEL } = require('./teardown');
const { WEIGHTS, NEW_GAME_DAYS } = require('./market');

const LABEL = { ...Object.fromEntries(PATTERNS.map((p) => [p.id, p.label])), other: OTHER_LABEL };

const fmt = (n) => (n === null || n === undefined ? '–' : Number(n).toLocaleString('en-US'));
const pct = (n) => (n === null || n === undefined ? '–' : `${Math.round(n * 100)}%`);
const cell = (s) => String(s ?? '–').replace(/\|/g, '/').replace(/\s+/g, ' ').trim();
const robux = (n) => (n === null || n === undefined ? '–' : `R$${fmt(n)}`);

function topPatterns(t, n = 4) {
  const counts = {};
  for (const src of [t.monetization.passes.patterns.counts, t.monetization.products.patterns.counts]) {
    for (const [k, v] of Object.entries(src)) if (k !== 'other') counts[k] = (counts[k] || 0) + v;
  }
  return Object.entries(counts).sort((a, b) => b[1] - a[1]).slice(0, n).map(([k]) => k).join(', ') || '–';
}

function renderReport(snapshot, { blueprints = [], topN = 25 } = {}) {
  const t = [...snapshot.teardowns].sort((a, b) => a.earningRank - b.earningRank);
  const date = snapshot.generatedAt.slice(0, 10);
  const out = [];

  out.push(`# Roblox market scan — ${date}`);
  out.push('');
  out.push(`Source: Roblox's own **${snapshot.source.chart}** chart (${snapshot.source.filters}). ${snapshot.source.definition}`);
  out.push('');
  out.push(`Torn down: the top ${t.length} earners — details, every game pass, and up to 250 developer products each.${snapshot.errors.length ? ` ${snapshot.errors.length} store lookups failed and are listed at the end.` : ''}`);
  out.push('');

  // ---- headline
  const best = snapshot.genres[0];
  const standouts = t.filter((g) => g.earningEfficiency > 0).sort((a, b) => b.earningEfficiency - a.earningEfficiency).slice(0, 10);
  out.push('## Headline');
  out.push('');
  out.push(`- **Best opening:** ${best.genre} — ${best.earners} of the top ${t.length} earners, ${pct(best.newcomerShare)} of them under a year old, opportunity score ${best.opportunity.score}/100.`);
  const young = t.filter((g) => g.ageDays !== null && g.ageDays < 180).slice(0, 5);
  if (young.length) out.push(`- **Under 6 months old and already a top earner:** ${young.map((g) => `${cell(g.name)} (#${g.earningRank}, ${g.ageDays}d)`).join('; ')}.`);
  if (standouts.length) out.push(`- **Earns far above its player count:** ${standouts.slice(0, 5).map((g) => `${cell(g.name)} (#${g.earningRank} by Robux, #${g.playingRankWithinEarners} by players)`).join('; ')}.`);
  out.push('');

  // ---- top earners
  out.push(`## Top ${Math.min(topN, t.length)} earners`);
  out.push('');
  out.push('| # | Game | Genre / subgenre | Playing | Like % | Age (d) | Updated (d ago) | Passes | Pass price range | Products | Store leans on | Earn vs players |');
  out.push('|---|---|---|---|---|---|---|---|---|---|---|---|');
  for (const g of t.slice(0, topN)) {
    const m = g.monetization;
    out.push(`| ${g.earningRank} | [${cell(g.name)}](${g.url}) | ${cell(g.genre)} / ${cell(g.subgenre)} | ${fmt(g.playing)} | ${g.likeRatio ?? '–'} | ${fmt(g.ageDays)} | ${fmt(g.daysSinceUpdate)} | ${m.passes.onSaleCount} | ${m.passes.min ? `${robux(m.passes.min)}–${robux(m.passes.max)}` : '–'} | ${m.products.onSaleCount} | ${cell(topPatterns(g))} | ${g.earningEfficiency > 0 ? '+' : ''}${g.earningEfficiency} |`);
  }
  out.push('');
  out.push('*Earn vs players* = rank by players minus rank by Robux, within this list. +40 means the game sits 40 places higher on Robux spent than its player count alone would put it.');
  out.push('');

  // ---- genres
  out.push('## Where the Robux is, by genre');
  out.push('');
  out.push('| Genre | Score | Top-earner slots | Best rank | Under 1 yr | #1 holds of players | Median earn vs players | Median passes | Median pass price | Paid random | Updated (median d ago) |');
  out.push('|---|---|---|---|---|---|---|---|---|---|---|');
  for (const s of snapshot.genres) {
    out.push(`| ${cell(s.genre)} | **${s.opportunity.score}** | ${s.earners} | #${s.bestEarningRank} | ${pct(s.newcomerShare)} | ${pct(s.leaderPlayingShare)} | ${s.medianEfficiency ?? '–'} | ${s.medianPassCount ?? '–'} | ${robux(s.medianPassPrice)} | ${pct(s.paidRandomShare)} | ${s.medianDaysSinceUpdate ?? '–'} |`);
  }
  out.push('');
  out.push(`Score (0–100) = ${Object.entries(WEIGHTS).map(([k, w]) => `${w}×${k}`).join(' + ')}, each component scaled 0–1, damped for genres with fewer than 3 earners. A ranking aid, not a forecast.`);
  out.push('');

  // ---- per-genre store breakdown for the top 3
  for (const s of snapshot.genres.slice(0, 3)) {
    out.push(`### ${s.genre} — how the winners charge`);
    out.push('');
    out.push(`Subgenres on the chart: ${s.subgenres.map((x) => `${x.name} (${x.earners})`).join(', ')}. Leaders: ${s.leaders.map((l) => `${cell(l.name)} #${l.earningRank}`).join(', ')}.`);
    if (s.newcomerExamples.length) out.push(`Young games breaking in: ${s.newcomerExamples.map((n) => `${cell(n.name)} (#${n.earningRank}, ${n.ageDays}d old)`).join(', ')}.`);
    out.push('');
    out.push('| Store pattern | Share of genre earners selling it | Median pass price | Median product price |');
    out.push('|---|---|---|---|');
    for (const [id, share] of Object.entries(s.patternAdoption).sort((a, b) => b[1] - a[1])) {
      out.push(`| ${LABEL[id] || id} | ${pct(share)} | ${robux(s.patternPassPrice[id])} | ${robux(s.patternProductPrice[id])} |`);
    }
    out.push('');
  }

  // ---- standout stores
  if (standouts.length) {
    out.push('## Stores to study first (earning far above player count)');
    out.push('');
    for (const g of standouts.slice(0, 5)) {
      out.push(`**${cell(g.name)}** — #${g.earningRank} by Robux, #${g.playingRankWithinEarners} by players, ${g.genre}/${g.subgenre || '–'}.`);
      const list = g.monetization.passList.slice(0, 8).map((p) => `${cell(p.name)} ${robux(p.price)}`).join(' · ');
      if (list) out.push(`Top passes: ${list}`);
      out.push('');
    }
  }

  // ---- blueprints
  if (blueprints.length) {
    out.push('## Build blueprints (original games on proven structure)');
    out.push('');
    for (const b of blueprints) {
      out.push(`### ${b.genre} (loop basis: ${b.loopBasis})`);
      out.push('');
      out.push(`Core loop: ${b.coreLoop.join(' → ')}.`);
      out.push('');
      if (b.store.gamePasses.length) {
        out.push('Launch store — game passes:');
        for (const p of b.store.gamePasses) out.push(`- ${p.label}: **${robux(p.suggestedPrice)}** (market median ${robux(p.marketMedianPrice)}, sold by ${pct(p.adoption)} of genre earners)`);
      }
      if (b.store.developerProducts.length) {
        out.push('Developer products:');
        for (const p of b.store.developerProducts) out.push(`- ${p.label}: **${robux(p.suggestedPrice)}** (market median ${robux(p.marketMedianPrice)})`);
      }
      if (b.store.currencyLadder.length) out.push(`Currency pack ladder: ${b.store.currencyLadder.map(robux).join(' / ')}`);
      out.push(`Live ops: ship an update at least every ${b.liveOps.updateEveryDays} days. ${b.liveOps.basis}`);
      out.push(`Compliance: ${b.compliance[0]}`);
      out.push(`Identity: **not yet set** — name, theme, characters and art must be our own and pass \`npm run roblox:check\` before any build.`);
      out.push('');
    }
  }

  // ---- method
  out.push('## Method & limits');
  out.push('');
  out.push('- **Rank, not revenue.** Roblox publishes no revenue per game. The Top Earning order is Roblox\'s own ranking by Robux spent in 7 days; no Robux totals are estimated here, because any figure would be invented.');
  out.push(`- **Store patterns** come from keyword matching on pass/product names. Items no keyword matches are counted as "${OTHER_LABEL}", not guessed.`);
  out.push('- **Developer products** are capped at 250 per game; some games sell more.');
  out.push(`- **New game** = created under ${NEW_GAME_DAYS} days before the scan. Age is from the universe's creation date, which can predate a relaunch.`);
  out.push('- **"Updated"** is Roblox\'s last-publish stamp. Top earners publish almost daily, so it shows they are actively maintained, not how often content ships.');
  out.push('- **Chart filters** change the order (device, country). This scan uses the filters shown at the top.');
  out.push('');

  if (snapshot.errors.length) {
    out.push('## Failed lookups');
    out.push('');
    for (const e of snapshot.errors) out.push(`- ${cell(e.name)} (${e.universeId}) ${e.stage}: ${cell(e.error)}`);
    out.push('');
  }
  return out.join('\n');
}

module.exports = { renderReport };
