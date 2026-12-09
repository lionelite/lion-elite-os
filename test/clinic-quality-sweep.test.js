'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { QUALITY_NAME_REGEX, US_STATES, buildQualitySweepQuery } = require('../lib/discovery/clinic-overpass');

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

test('one area per state plus DC, each a valid ISO 3166-2 code', () => {
  assert.equal(US_STATES.length, 51);
  assert.equal(new Set(US_STATES.map(s => s.iso)).size, 51);
  for (const s of US_STATES) assert.match(s.iso, /^US-[A-Z]{2}$/);
});

test('the state query searches inside the state area and requires a website', () => {
  const q = buildQualitySweepQuery({ label: 'state-fl', iso: 'US-FL' });
  assert.match(q, /area\["ISO3166-2"="US-FL"\]\["admin_level"="4"\]->\.s;/);
  assert.equal((q.match(/\(area\.s\);/g) || []).length, 5);
  assert.equal((q.match(/website\|contact:website/g) || []).length, 5);
  assert.throws(() => buildQualitySweepQuery({ iso: 'Florida' }));
});
