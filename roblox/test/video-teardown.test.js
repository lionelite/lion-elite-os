'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const { parseReply, reviewVideoConcept } = require('../src/video-teardown');

const EXAMPLE = path.join(__dirname, '..', 'video-teardown', 'example-reply.json');
const example = () => JSON.parse(fs.readFileSync(EXAMPLE, 'utf8'));
const codes = (r) => r.blocks.map((b) => b.code);

test('the shipped example passes, so the prompt\'s own format is accepted', () => {
  const r = reviewVideoConcept(example());
  assert.equal(r.ok, true, JSON.stringify(r, null, 2));
  assert.ok(r.observations >= 7);
});

test('parseReply accepts a fenced ```json block and explains a non-JSON reply', () => {
  const doc = parseReply(`Here you go:\n\`\`\`json\n${JSON.stringify(example())}\n\`\`\`\nHope it helps!`);
  assert.equal(doc.concept.identity.name, 'Moonmoth Hollow');
  assert.throws(() => parseReply('Sure! The game is about pets.'), /only the JSON block/);
});

test('reusing a character name from the video is blocked, even when the game is not on the chart', () => {
  const doc = example();
  doc.concept.namedContent.push({ name: 'Tung Tung Champ', kind: 'pet' });
  const r = reviewVideoConcept(doc, []);
  assert.equal(r.ok, false);
  assert.ok(codes(r).includes('NAMED_CONTENT_REUSED'));
});

test('their names inside our description or store copy are blocked', () => {
  const doc = example();
  doc.concept.identity.description = 'Like Skibidi Lord, but with moths.';
  const r = reviewVideoConcept(doc);
  assert.ok(codes(r).includes('SOURCE_NAME_IN_COPY'));
});

test('a name that reads as the source game is blocked', () => {
  const doc = example();
  doc.concept.identity.name = 'Example Brainrot Pet Tycoons';
  const r = reviewVideoConcept(doc);
  assert.ok(codes(r).includes('NAME_TOO_SIMILAR'));
});

test('observations without a timestamp make the teardown unusable', () => {
  const doc = example();
  doc.teardown.coreLoop[0].timestamp = 'early on';
  const r = reviewVideoConcept(doc);
  assert.equal(r.ok, false);
  assert.match(r.teardownProblems.join('\n'), /coreLoop\[0\] has no mm:ss timestamp/);
});

test('a paid random item must disclose odds in its listing', () => {
  const doc = example();
  doc.concept.store[1].description = 'One random moth!';
  const r = reviewVideoConcept(doc);
  assert.match(r.conceptProblems.join('\n'), /paid random item/);
});

test('a concept with no twist, no assets declared, or an asset of unknown source is blocked', () => {
  const doc = example();
  doc.concept.twist = '';
  doc.concept.assets = [];
  let r = reviewVideoConcept(doc);
  assert.match(r.conceptProblems.join('\n'), /twist is empty/);
  assert.ok(codes(r).includes('ASSET_PROVENANCE'));

  const ripped = example();
  ripped.concept.assets = [{ name: 'Creature models', source: 'downloaded from the original game' }];
  r = reviewVideoConcept(ripped);
  assert.ok(codes(r).includes('ASSET_PROVENANCE'));
});

test('a concept copying a top earner\'s name is blocked by the market comparison', () => {
  const doc = example();
  doc.concept.identity.name = 'Grow a Garden';
  const r = reviewVideoConcept(doc, [{ name: 'Grow a Garden 🌶️', description: '', monetization: { passList: [], productSample: [] } }]);
  assert.ok(codes(r).includes('NAME_TOO_SIMILAR'));
});
