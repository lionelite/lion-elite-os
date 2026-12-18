'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { QUALITY_NAME_REGEX, qualityTiles, buildQualityTiles, buildQualitySweepQuery } = require('../lib/discovery/clinic-overpass');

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

test('tiles are half-degree boxes around every metro, with no duplicates', () => {
  const tiles = qualityTiles();
  assert.ok(tiles.length > 100);
  assert.equal(new Set(tiles.map(t => t.label)).size, tiles.length);
  for (const t of tiles) assert.ok(t.north - t.south <= 0.5 + 1e-9 && t.east - t.west <= 0.5 + 1e-9, t.label);
  const covers = (lat, lon) => tiles.some(t => lat >= t.south && lat < t.north && lon >= t.west && lon < t.east);
  // Miami metro plus Boca Raton and Homestead, LA plus Irvine: the suburbs the metro boxes miss.
  for (const [lat, lon] of [[25.77, -80.19], [26.36, -80.08], [25.47, -80.48], [34.05, -118.24], [33.68, -117.83]]) {
    assert.ok(covers(lat, lon), `${lat},${lon}`);
  }
});

test('buildQualityTiles merges overlapping metros', () => {
  const box = { south: 25.7, west: -80.3, north: 25.9, east: -80.1 };
  assert.equal(buildQualityTiles([box, box]).length, buildQualityTiles([box]).length);
});

test('the tile query is a bbox query with the name filter and a website on every statement', () => {
  const q = buildQualitySweepQuery({ label: 't', south: 25, west: -81, north: 26, east: -80 });
  assert.match(q, /\[bbox:25,-81,26,-80\];/);
  assert.equal((q.match(/\["name"~/g) || []).length, 5);
  assert.equal((q.match(/website\|contact:website/g) || []).length, 5);
  assert.throws(() => buildQualitySweepQuery({ south: 20, west: -90, north: 25, east: -80 }));
});
