'use strict';

// One market scan: read the public charts, pull details and the full store for
// every top earner, and produce a dated snapshot. The snapshot is the unit of
// record; reports and blueprints are rebuilt from it, so they can be
// regenerated offline and compared day over day.

const { SORTS } = require('./roblox-client');
const { buildTeardown, addEarningEfficiency } = require('./teardown');
const { analyzeMarket } = require('./market');

async function mapLimit(items, limit, fn) {
  const out = new Array(items.length);
  let next = 0;
  async function worker() {
    while (next < items.length) {
      const i = next++;
      out[i] = await fn(items[i], i);
    }
  }
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, worker));
  return out;
}

/**
 * @param {object} client            from createClient()
 * @param {object} [opts]
 * @param {number} [opts.top=100]    how many top earners to tear down
 * @param {number} [opts.pages=3]    chart pages to read (≈100 games per page)
 * @param {Function} [opts.log]
 */
async function runScan(client, { top = 100, pages = 3, now = new Date(), log = () => {} } = {}) {
  const charts = {};
  for (const sortId of SORTS) {
    try {
      charts[sortId] = await client.getSort(sortId, { pages: sortId === 'top-earning' ? pages : 1 });
      log(`chart ${sortId}: ${charts[sortId].games.length} games`);
    } catch (err) {
      // A missing secondary chart degrades the report; a missing earning chart
      // means there is nothing to analyze.
      if (sortId === 'top-earning') throw err;
      log(`chart ${sortId}: failed (${err.message})`);
      charts[sortId] = { sortId, error: err.message, games: [] };
    }
  }

  const earners = charts['top-earning'].games.slice(0, top);
  const details = await client.getGameDetails(earners.map((g) => g.universeId));
  log(`details: ${details.size}/${earners.length}`);

  const rankIndex = {};
  for (const sortId of SORTS) {
    if (sortId === 'top-earning') continue;
    for (const g of charts[sortId].games) (rankIndex[g.universeId] ||= {})[sortId] = g.rank;
  }

  const errors = [];
  const teardowns = await mapLimit(earners, 4, async (chart) => {
    let passes = [];
    let products = [];
    let catalogComplete = true;
    try {
      passes = await client.getGamePasses(chart.universeId);
    } catch (err) {
      catalogComplete = false;
      errors.push({ universeId: chart.universeId, name: chart.name, stage: 'passes', error: err.message });
    }
    try {
      products = await client.getDeveloperProducts(chart.universeId);
    } catch (err) {
      catalogComplete = false;
      errors.push({ universeId: chart.universeId, name: chart.name, stage: 'products', error: err.message });
    }
    return buildTeardown({
      chart,
      details: details.get(chart.universeId) || null,
      passes,
      products,
      ranks: rankIndex[chart.universeId] || {},
      now,
      catalogComplete,
    });
  });
  addEarningEfficiency(teardowns);
  log(`teardowns: ${teardowns.length} (${errors.length} store lookups failed)`);

  return buildSnapshot({ charts, teardowns, errors, now, top });
}

function buildSnapshot({ charts, teardowns, errors = [], now = new Date(), top }) {
  const earning = charts['top-earning'];
  return {
    generatedAt: now.toISOString(),
    source: {
      chart: earning.displayName,
      definition: earning.definition,
      filters: earning.appliedFilters,
      note: 'Rank on the Top Earning chart is Roblox\'s own ordering by Robux spent in the last 7 days. Roblox publishes no revenue figures, so this system reports ranks and store prices, never invented Robux totals.',
    },
    top,
    charts: Object.fromEntries(
      Object.entries(charts).map(([id, c]) => [id, { displayName: c.displayName, error: c.error || null, games: c.games }]),
    ),
    teardowns,
    genres: analyzeMarket(teardowns),
    errors,
  };
}

module.exports = { runScan, buildSnapshot, mapLimit };
