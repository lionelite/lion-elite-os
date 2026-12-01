'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { classifyItem, priceStats, buildTeardown, addEarningEfficiency, median } = require('../src/teardown');
const { analyzeMarket, monetizationStandouts } = require('../src/market');
const { buildBlueprint, storePrice, REPEATABLE } = require('../src/blueprint');
const { NOW, gameDetails } = require('./helpers');

test('classifyItem recognises store conventions seen on real top earners', () => {
  const cases = {
    VIP: ['vip'],
    '2x Coins': ['multiplier'],
    '5000 Ornaments': ['currency_pack'],
    'Gems (HUGE) [+2,000]': ['currency_pack'],
    'Battlepass Season 7': ['battle_pass'],
    'Admin Commands': ['admin'],
    'Infinite Stamina': ['perk'],
    'Sell Anywhere': ['convenience'],
    'Starter Pack': ['starter'],
  };
  for (const [name, expected] of Object.entries(cases)) {
    for (const id of expected) assert.ok(classifyItem({ name }).includes(id), `${name} → ${id} (got ${classifyItem({ name })})`);
  }
  assert.ok(classifyItem({ name: 'Lucky Egg x3' }).includes('paid_random'));
  assert.ok(classifyItem({ name: 'Lucky Egg x3' }).includes('luck'));
});

test('an item no keyword matches is reported as other, never guessed', () => {
  assert.deepEqual(classifyItem({ name: 'Dynamotitan' }), ['other']);
  assert.deepEqual(classifyItem({ name: 'Kitsune' }), ['other']);
});

test('priceStats ignores off-sale and free items and buckets the ladder', () => {
  const s = priceStats([
    { price: 49, isForSale: true },
    { price: 299, isForSale: true },
    { price: 799, isForSale: true },
    { price: 2499, isForSale: true },
    { price: 9999, isForSale: false },
    { price: 0, isForSale: true },
  ]);
  assert.equal(s.count, 4);
  assert.equal(s.min, 49);
  assert.equal(s.max, 2499);
  assert.equal(s.median, 549);
  assert.deepEqual(s.ladder, { under100: 1, '100to499': 1, '500to999': 1, '1000plus': 1 });
  assert.equal(median([]), null);
});

function teardown(rank, name, { playing, genre = 'Simulation', sub = 'Tycoon', age = 400, passes = [], products = [] }) {
  return buildTeardown({
    chart: { universeId: rank, rootPlaceId: rank * 10, name, rank, playerCount: playing, upVotes: 90, downVotes: 10 },
    details: gameDetails(rank, name, { genre, sub, createdDaysAgo: age }),
    passes: passes.map(([n, p]) => ({ name: n, price: p, isForSale: true })),
    products: products.map(([n, p]) => ({ name: n, price: p, isForSale: true })),
    now: NOW,
  });
}

function market() {
  const list = [
    teardown(1, 'Alpha Tycoon', { playing: 85000, age: 100, passes: [['VIP', 299], ['2x Cash', 249], ['Extra Slots', 199]], products: [['1000 Cash', 99], ['Lucky Spin', 49]] }),
    teardown(2, 'Beta Fighters', { playing: 90000, genre: 'Action', sub: 'Battlegrounds & Fighting', age: 2000, passes: [['VIP', 399]] }),
    teardown(3, 'Gamma Tycoon', { playing: 5000, age: 200, passes: [['VIP', 249], ['2x Cash', 199]], products: [['500 Cash', 49], ['Lucky Spin', 59]] }),
    teardown(4, 'Delta Sim', { playing: 20000, sub: 'Incremental Simulator', age: 900, passes: [['Auto Collect', 149], ['2x Cash', 299]] }),
    teardown(5, 'Epsilon Social', { playing: 80000, genre: 'Social', sub: 'Hangout', age: 3000 }),
  ];
  return addEarningEfficiency(list);
}

test('buildTeardown derives like ratio, age and store summary from public fields', () => {
  const t = market()[0];
  assert.equal(t.likeRatio, 90);
  assert.equal(t.ageDays, 100);
  assert.equal(t.genre, 'Simulation');
  assert.equal(t.monetization.passes.onSaleCount, 3);
  assert.ok(t.monetization.patterns.includes('vip'));
  assert.ok(t.monetization.hasPaidRandom, 'Lucky Spin is paid random');
  assert.equal(t.url, 'https://www.roblox.com/games/10');
});

test('earning efficiency = rank by players minus rank by Robux', () => {
  const byName = Object.fromEntries(market().map((t) => [t.name, t]));
  // Gamma: #3 by Robux but last (#5) by players → earns above its size.
  assert.equal(byName['Gamma Tycoon'].earningEfficiency, 2);
  // Epsilon: #5 by Robux, #3 by players → earns below its size.
  assert.equal(byName['Epsilon Social'].earningEfficiency, -2);
  assert.equal(byName['Alpha Tycoon'].earningEfficiency, 1);
  assert.equal(monetizationStandouts(market())[0].name, 'Gamma Tycoon');
});

test('analyzeMarket ranks genres and damps a single-game genre', () => {
  const genres = analyzeMarket(market());
  assert.equal(genres[0].genre, 'Simulation');
  const sim = genres[0];
  assert.equal(sim.earners, 3);
  assert.equal(sim.newcomers, 2);
  assert.equal(sim.patternAdoption.vip, 0.67);
  assert.equal(sim.patternAdoption.multiplier, 1);
  const social = genres.find((g) => g.genre === 'Social');
  assert.equal(social.leaderPlayingShare, 1);
  assert.ok(social.opportunity.sampleFactor < 1);
  assert.ok(social.opportunity.score < sim.opportunity.score);
  for (const g of genres) assert.ok(g.opportunity.score >= 0 && g.opportunity.score <= 100);
});

test('storePrice rounds to prices that read like a Roblox store', () => {
  assert.equal(storePrice(256), 249);
  assert.equal(storePrice(137), 139);
  assert.equal(storePrice(1240), 1199);
  assert.equal(storePrice(23), 24);
  assert.equal(storePrice(0), null);
});

test('blueprint: proven store, repeatable-only products, no identity, odds disclosure first', () => {
  const sim = analyzeMarket(market()).find((g) => g.genre === 'Simulation');
  const b = buildBlueprint(sim);
  assert.equal(b.loopBasis, 'Tycoon');
  assert.ok(b.store.gamePasses.length > 0 && b.store.gamePasses.length <= 8);
  assert.ok(b.store.gamePasses.every((p) => p.adoption >= 0.4));
  assert.ok(b.store.gamePasses.every((p) => p.pattern !== 'currency_pack'), 'currency is sold as products, not passes');
  assert.ok(b.store.developerProducts.every((p) => REPEATABLE.has(p.pattern)), 'a VIP developer product would be a one-time unlock sold as a repeat purchase');
  assert.deepEqual(b.identity, { name: null, theme: null, description: null });
  assert.ok(b.studiedGames.includes('Alpha Tycoon'));
  // Paid random sold by ≥40% of earners here → odds disclosure leads compliance.
  assert.match(b.compliance[0], /odds/);
  assert.ok(b.compliance.some((c) => /ArePaidRandomItemsRestricted/.test(c)));
  assert.ok(b.systems.some((s) => /ProcessReceipt/.test(s)));
});
