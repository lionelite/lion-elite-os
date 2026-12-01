'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { checkOriginality, normalizeName, isDistinctiveName } = require('../src/originality');
const { runScan } = require('../src/scan');
const { renderReport } = require('../src/report');
const { buildBlueprint } = require('../src/blueprint');
const { NOW, chartGame, gameDetails, pass, product, stubClient } = require('./helpers');

const scanned = [
  {
    name: '[🩷UPD 21.5⛩️] Steal An Egg',
    description: 'Steal eggs from other players, hatch them in your base and defend your nest from raiders every night.',
    monetization: { passList: [{ name: '[-50%!] Dynamotitan!', patterns: ['paid_random'] }, { name: 'VIP', patterns: ['vip'] }], productSample: [{ name: '2x Coins', patterns: ['multiplier'] }] },
  },
  { name: 'Mega Tycoon', description: 'Build the biggest tycoon.', monetization: { passList: [], productSample: [] } },
];

const original = {
  identity: { name: 'Cloudcrafter Foundry', theme: 'Sky-island forges', description: 'Claim a floating island, build cloud-forges that drip ore and rebirth to climb the sky ladder.' },
  namedContent: [{ name: 'Stormwhisk' }, { name: 'VIP' }, { name: '2x Coins' }],
  assets: [{ name: 'forge.rbxm', source: 'original' }, { name: 'font', source: 'licensed', licenceRef: 'OFL-1.1' }],
};

test('normalizeName strips emoji, update tags and bracketed noise', () => {
  assert.equal(normalizeName('[🩷UPD 21.5⛩️] Steal An Egg'), 'steal an egg');
  assert.equal(normalizeName('Fisch 🦃 [FISCHGIVING]'), 'fisch');
});

test('an original identity on a proven structure passes', () => {
  const r = checkOriginality(original, scanned);
  assert.equal(r.ok, true, JSON.stringify(r.blocks));
});

test('a blueprint with no identity is blocked: it cannot be built yet', () => {
  const r = checkOriginality({ identity: { name: null, theme: '', description: null } }, scanned);
  assert.equal(r.ok, false);
  assert.deepEqual(r.blocks.map((b) => b.field).sort(), ['description', 'name', 'theme']);
});

test('a look-alike name is blocked, however it is dressed up', () => {
  for (const name of ['Steal An Egg', 'Steal A Egg!', 'STEAL AN EGG 2', '🥚 Steal an Egg [UPD 3]']) {
    const r = checkOriginality({ ...original, identity: { ...original.identity, name } }, scanned);
    assert.ok(r.blocks.some((b) => b.code === 'NAME_TOO_SIMILAR'), name);
  }
});

test('sharing a genre word is fine; sharing a distinctive word is flagged for a human', () => {
  const tycoon = checkOriginality({ ...original, identity: { ...original.identity, name: 'Cloud Tycoon' } }, scanned);
  assert.equal(tycoon.ok, true);
  assert.equal(tycoon.warnings.length, 0);
  const egg = checkOriginality({ ...original, identity: { ...original.identity, name: 'Dragon Nest Raiders' } }, [{ name: 'Nest Raiders Online', monetization: {} }]);
  assert.ok(egg.warnings.some((w) => w.code === 'SHARED_DISTINCTIVE_TERM'));
});

test('a lifted description is blocked', () => {
  const r = checkOriginality({ ...original, identity: { ...original.identity, description: 'Steal eggs from other players, hatch them in your base and defend your nest from raiders!' } }, scanned);
  assert.ok(r.blocks.some((b) => b.code === 'DESCRIPTION_COPIED'));
});

test('their named content is blocked even when its pass matched a store keyword; store conventions are not', () => {
  assert.equal(isDistinctiveName(normalizeName('VIP')), false);
  assert.equal(isDistinctiveName(normalizeName('2x Coins')), false);
  assert.equal(isDistinctiveName(normalizeName('Dynamotitan')), true);
  const r = checkOriginality({ ...original, namedContent: [{ name: 'Dynamotitan' }] }, scanned);
  assert.ok(r.blocks.some((b) => b.code === 'NAMED_CONTENT_REUSED' && /Steal An Egg/.test(b.against)));
});

test('every asset needs provenance; licensed assets need a licence reference', () => {
  const r = checkOriginality({ ...original, assets: [{ name: 'ripped.rbxm', source: 'copied' }, { name: 'nosrc.png' }, { name: 'font', source: 'licensed' }] }, scanned);
  assert.equal(r.blocks.filter((b) => b.code === 'ASSET_PROVENANCE').length, 3);
});

function fixtureClient(extra = {}) {
  const earning = [
    chartGame(1, 'Orchard Tycoon', { playing: 40000 }),
    chartGame(2, 'Clash Arena', { playing: 90000, genre: 'Action' }),
    chartGame(3, 'Hive Tycoon', { playing: 3000 }),
  ];
  return stubClient({
    charts: { 'top-earning': earning, 'top-playing-now': [earning[1], earning[0]], 'top-trending': [], 'up-and-coming': [earning[2]] },
    details: {
      1: gameDetails(1, 'Orchard Tycoon', { createdDaysAgo: 90, description: 'Grow an orchard.' }),
      2: gameDetails(2, 'Clash Arena', { genre: 'Action', sub: 'Battlegrounds & Fighting', createdDaysAgo: 1500 }),
      3: gameDetails(3, 'Hive Tycoon', { createdDaysAgo: 300 }),
    },
    passes: {
      1: [pass(11, 'VIP', 299), pass(12, '2x Cash', 249)].map((p) => ({ ...p, name: p.displayName, description: '' })),
      3: [pass(31, '2x Cash', 199)].map((p) => ({ ...p, name: p.displayName, description: '' })),
    },
    products: {
      1: [{ id: 1, name: '1000 Cash', price: 99, isForSale: true }],
    },
    ...extra,
  });
}

test('runScan: charts → details → full store → snapshot, with cross-chart ranks', async () => {
  const snap = await runScan(fixtureClient(), { now: NOW, top: 10 });
  assert.equal(snap.teardowns.length, 3);
  assert.equal(snap.errors.length, 0);
  assert.match(snap.source.note, /never invented Robux totals/);
  const orchard = snap.teardowns.find((t) => t.name === 'Orchard Tycoon');
  assert.equal(orchard.otherRanks['top-playing-now'], 2);
  assert.equal(orchard.description, 'Grow an orchard.');
  assert.equal(orchard.monetization.passes.onSaleCount, 2);
  assert.equal(snap.genres[0].genre, 'Simulation');
});

test('runScan tolerates a failed secondary chart or store lookup, records it, and fails on the earning chart', async () => {
  const snap = await runScan(fixtureClient({ failSorts: ['top-trending'], failPasses: [3] }), { now: NOW });
  assert.equal(snap.charts['top-trending'].error, 'top-trending down');
  assert.equal(snap.errors.length, 1);
  assert.equal(snap.teardowns.find((t) => t.name === 'Hive Tycoon').monetization.catalogComplete, false);
  await assert.rejects(runScan(fixtureClient({ failSorts: ['top-earning'] }), { now: NOW }), /top-earning down/);
});

test('report states its method: ranks, not invented revenue', async () => {
  const snap = await runScan(fixtureClient(), { now: NOW });
  const md = renderReport(snap, { blueprints: [buildBlueprint(snap.genres[0])] });
  assert.match(md, /# Roblox market scan — 2026-12-01/);
  assert.match(md, /Rank, not revenue/);
  assert.match(md, /\| 1 \| \[Orchard Tycoon\]/);
  assert.match(md, /Identity: \*\*not yet set\*\*/);
  // R$ is a Robux store price; a bare $ figure would be an invented revenue number.
  assert.doesNotMatch(md, /estimated revenue|(?<!R)\$\d/i, 'no dollar or revenue estimates');
  assert.match(md, /R\$299/);
});
