'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { QUALITY_NAME_REGEX, QUALITY_TILES, buildQualitySweepQuery } = require('../lib/discovery/clinic-overpass');

const matches = name => new RegExp(QUALITY_NAME_REGEX, 'i').test(name);

test('quality names: the services that buy peptides match', () => {
  for (const n of ['Miami Medical Weight Loss', 'Low T Center', 'Elite TRT', 'IV Lounge Miami', 'Drip Hydration',
    "Men's Health Boutique", 'Gainesville BHRT', 'Glow Med Spa', 'Ageless Longevity Institute', 'Peptide Clinic of Austin']) {
    assert.equal(matches(n), true, n);
  }
});

test('quality names: look-alikes and chemo infusion centers do not', () => {
  for (const n of ['Olive Garden Spa', 'Vivid Family Clinic', 'Family Practice', 'Infusion Center of Tampa', 'Ivy Pediatrics']) {
    assert.equal(matches(n), false, n);
  }
});

test('the tile grid covers the lower 48 plus Hawaii and Anchorage, each a valid box', () => {
  assert.ok(QUALITY_TILES.length > 1400);
  assert.equal(new Set(QUALITY_TILES.map(t => t.label)).size, QUALITY_TILES.length);
  const covers = (lat, lon) => QUALITY_TILES.some(t => lat >= t.south && lat < t.north && lon >= t.west && lon < t.east);
  for (const [lat, lon] of [[25.77, -80.19], [47.61, -122.33], [44.98, -93.27], [32.78, -96.8], [21.31, -157.86], [61.22, -149.9]]) {
    assert.ok(covers(lat, lon), `${lat},${lon}`);
  }
});

test('the tile query is a bbox query with the name filter and a website on every statement', () => {
  const q = buildQualitySweepQuery({ label: 't', south: 25, west: -81, north: 26, east: -80 });
  assert.match(q, /\[bbox:25,-81,26,-80\];/);
  assert.equal((q.match(/\["name"~/g) || []).length, 5);
  assert.equal((q.match(/website\|contact:website/g) || []).length, 5);
  assert.throws(() => buildQualitySweepQuery({ south: 20, west: -90, north: 25, east: -80 }));
});
