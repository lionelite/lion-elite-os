'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { harvestVerdict, STALE_HARVEST_DAYS } = require('../scripts/ops-status');

const NOW = Date.parse('2026-12-14T14:00:00Z');
const daysAgo = (n) => new Date(NOW - n * 86400000).toISOString();

test('a recent harvest with yield is ok', () => {
  const v = harvestVerdict([25, 22, 0], daysAgo(0.5), NOW);
  assert.equal(v.level, 'ok');
  assert.match(v.finding, /47 new leads/);
});

test('an old harvest is not reported healthy, whatever its yield was', () => {
  const v = harvestVerdict([22, 25, 25], daysAgo(24), NOW);
  assert.equal(v.level, 'warn');
  assert.match(v.finding, /No harvest run in 24 days/);
  assert.match(v.finding, /history, not current yield/);
});

test('staleness is checked before the zero-yield rule', () => {
  const v = harvestVerdict([0, 0, 0, 0], daysAgo(STALE_HARVEST_DAYS + 1), NOW);
  assert.equal(v.level, 'warn');
});

test('consecutive zero runs on a live harvest are still stalled', () => {
  const v = harvestVerdict([0, 0, 0, 12], daysAgo(0.2), NOW);
  assert.equal(v.level, 'stalled');
});

test('no commits and an undatable newest run both warn', () => {
  assert.equal(harvestVerdict([], null, NOW).level, 'warn');
  assert.equal(harvestVerdict([5], 'not-a-date', NOW).level, 'warn');
});
