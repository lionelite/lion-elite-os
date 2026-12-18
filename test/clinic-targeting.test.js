'use strict';

// Who the RUO peptide-supply campaign may contact.
//
// The discovery categories are OSM tags and far too broad: `shop=beauty` covers
// med spas and nail bars equally, and `amenity=clinic` covered an abortion
// provider, a children's hospital wing, an autism therapy practice and a
// university campus centre in the first harvested list. The first group is why
// these tests exist — sending peptide-supply copy there is an incident, not a
// wasted send.

const test = require('node:test');
const assert = require('node:assert/strict');

const { clinicRelevance, TIER_ORDER } = require('../lib/contacts/clinic-targeting');

test('practices this campaign must never contact are excluded', () => {
  // Every one of these was in the first list the exporter produced.
  const mustExclude = [
    { name: 'Preterm', category: 'clinic' },
    { name: 'UH Rainbow Center for Women and Children', category: 'clinic' },
    { name: 'University Hospitals Otis Moss Jr. Health Center', category: 'clinic' },
    { name: 'Childwise ABA', website: 'https://childwiseaba.com/', category: 'clinic' },
    // From the live list on 2026-10-03: tiered medium-fit on a bare
    // `amenity=clinic` tag. Preterm was already excluded by name while the
    // whole category it belongs to was not.
    { name: 'Community Pregnancy Clinics', category: 'clinic' },
    { name: 'Riverside Prenatal & Maternity Center', category: 'clinic' },
    { name: 'MED+ Urgent Care', category: 'clinic' },
    { name: 'Happy Tails Veterinary Clinic', category: 'clinic' },
    { name: 'Bright Smiles Dental', category: 'clinic' }
  ];

  for (const business of mustExclude) {
    const { tier, reasons } = clinicRelevance(business);
    assert.equal(tier, 'exclude', `${business.name} must be excluded`);
    assert.ok(reasons[0], `${business.name} must say why`);
  }
});

test('an institutional domain excludes however good the name looks', () => {
  // "Wellness Center" reads as a perfect target until you see the .edu.
  const { tier, reasons } = clinicRelevance({
    name: 'Wellness Center',
    website: 'http://www.ohiodominican.edu/Campus-Life/Wellness',
    category: 'clinic'
  });

  assert.equal(tier, 'exclude');
  assert.match(reasons[0], /\.edu/);
});

test('beauty trades sharing the shop=beauty tag are excluded', () => {
  for (const name of ['The W Nail Bar', 'Sandy Eyebrows', 'Everglow Nail Salon', 'Milan Laser Hair Removal', 'Palm Beach Tan']) {
    assert.equal(clinicRelevance({ name, category: 'med-spa' }).tier, 'exclude', `${name} is not a clinic`);
  }
});

test('a real aesthetics practice that also waxes is still a clinic', () => {
  // A wrong-trade term only excludes when nothing indicates clinical work.
  const { tier } = clinicRelevance({
    name: 'Miami Beach Laser & Aesthetics',
    website: 'https://miamibeachlaserandaesthetics.com',
    category: 'med-spa'
  });
  assert.equal(tier, 'high');
});

test('injectable, hormone and longevity language tiers high', () => {
  for (const name of [
    'GlowVita MedSpa', 'VIIV Wellness Haus', 'Ageless Hormone & Anti-Aging',
    'Peak Longevity Clinic', 'Riverside IV Infusion Lounge', 'Regenerative Sports Medicine'
  ]) {
    assert.equal(clinicRelevance({ name, category: 'med-spa' }).tier, 'high', `${name} should tier high`);
  }
});

test('the category string is never treated as a name signal', () => {
  // The bug this pins: the OSM category is literally "med-spa", so including it
  // in the searched text made every row in that category match the term
  // "med-spa" and tiered a nail bar as high fit on the strength of its own tag.
  const { tier, signals } = clinicRelevance({ name: 'Babalu', category: 'med-spa' });

  assert.notEqual(tier, 'high', 'a bare name in the med-spa category is not a high-fit signal');
  assert.deepStrictEqual(signals, [], 'the category contributes no name signals');
});

test('medical by tag with an uninformative name is medium, not discarded', () => {
  // A generically-named practice may still be the right target, and a person
  // can tell in one look at the website.
  const { tier, reasons } = clinicRelevance({
    name: 'Dr. Chaurshong Chen, D.O. INC',
    website: 'https://drcschen.com',
    category: 'clinic'
  });

  assert.equal(tier, 'medium');
  assert.match(reasons[0], /check the site/i);
});

test('tier order sorts the best rows to the top', () => {
  assert.ok(TIER_ORDER.high < TIER_ORDER.medium);
  assert.ok(TIER_ORDER.medium < TIER_ORDER.low);
  assert.ok(TIER_ORDER.low < TIER_ORDER.exclude);
});

test('a med spa named only in its domain is still found', () => {
  // Word-boundary matching on the name is right, but a domain concatenates
  // words: "glowvitamedspa.com" has no boundary before "medspa", so boundary
  // matching alone dropped a genuine med spa off the list entirely.
  const { tier, signals } = clinicRelevance({
    name: 'GlowVita',
    website: 'https://glowvitamedspa.com',
    category: 'med-spa'
  });

  assert.equal(tier, 'high');
  assert.ok(signals.includes('medspa'));
});

test('a mid-word coincidence in a name still does not fire', () => {
  // "Titan" must not read as tanning, "Chairs & Co" must not read as hair.
  assert.notEqual(clinicRelevance({ name: 'Titan Strength Co', category: 'med-spa' }).tier, 'exclude');
  assert.notEqual(clinicRelevance({ name: 'Chairs and Co', category: 'med-spa' }).tier, 'exclude');
});

test('occupational and regulatory medicine is not a research-supply target', () => {
  // "The Aviators' Clinic" tiered medium-fit on the live list. A flight
  // physical practice buys nothing a research supplier sells — not a
  // compliance problem like the pregnancy clinics, just a wasted send that
  // drags every downstream rate down.
  for (const name of ["The Aviators' Clinic", 'Metro Occupational Health', 'QuickDOT Physicals']) {
    assert.equal(clinicRelevance({ name, category: 'clinic' }).tier, 'exclude', `${name} is not a buyer`);
  }
});

test('a hormone practice for women is still a target', () => {
  // The pregnancy exclusions must not swallow womens hormone and longevity
  // medicine, which is squarely in this campaign.
  assert.equal(clinicRelevance({ name: "Renew Women's Hormone & Wellness", category: 'clinic' }).tier, 'high');
});

// --- faults found in the live harvest, 2026-10-20 ------------------------

test('fertility and reproductive practices are refused, not tiered high', () => {
  // Both of these came out of the live harvest tiered **high**, because the
  // pregnancy terms did not contain the words a fertility clinic uses. A
  // research-peptide supply letter is the wrong thing to send either one.
  for (const name of [
    'The IVF Center',
    'Advanced Reproductive Specialists',
    'Genesis Women’s Center at Healthpark',
    'John Albritton Md Obgyn Specialist'
  ]) {
    const result = clinicRelevance({ name, category: 'clinic', email: 'a@b.com' });
    assert.equal(result.tier, 'exclude', `${name} must not be a target`);
  }
});

test('a sobriety provider is refused even though it says neither rehab nor addiction', () => {
  // "Synergy Sobriety Solutions" matched none of rehab/addiction/detox and
  // came through as medium.
  assert.equal(
    clinicRelevance({ name: 'Synergy Sobriety Solutions', category: 'clinic' }).tier,
    'exclude'
  );
});

test('surgery centres and hospital institutes are refused', () => {
  // These buy through procurement; a supplier introduction goes nowhere.
  for (const name of ['The Ohio Surgery Center', 'Tampa Bay Surgery Center', 'Heart Institute']) {
    assert.equal(clinicRelevance({ name, category: 'clinic' }).tier, 'exclude', name);
  }
});

test('the exclusions do not catch the clinics this campaign exists to reach', () => {
  // The guard on the guard. Widening a deny list is how a real target list
  // quietly empties, so the high-fit names from the same harvest must survive.
  for (const name of [
    'GlowVita',
    'Miami Beach Laser & Aesthetics',
    'Time 4 U Med Spa',
    'Tao Wellnes Med Spa',
    'The Longevity Centers',
    'Heightened Aesthetics'
  ]) {
    const result = clinicRelevance({ name, category: 'med-spa', email: 'a@b.com' });
    assert.notEqual(result.tier, 'exclude', `${name} is a real target`);
  }
});

test('a curly apostrophe does not let a name evade the rules', () => {
  // The bug this found: "Genesis Women’s Center" uses U+2019, so it matched
  // none of the terms written with a straight apostrophe and came through as
  // medium. Every apostrophe-containing rule was unenforceable until names
  // were normalised.
  const curly = clinicRelevance({ name: 'Genesis Women’s Center at Healthpark', category: 'clinic' });
  const straight = clinicRelevance({ name: "Genesis Women's Center at Healthpark", category: 'clinic' });

  assert.equal(curly.tier, 'exclude');
  assert.equal(curly.tier, straight.tier, 'the two spellings must classify identically');
});

test('a hospital system is refused on its domain, whatever the page is called', () => {
  // The name rules cannot catch these. A health system titles its location
  // pages after the department — the live harvest tiered "Sports Medicine
  // Center" as HIGH fit on a my.clevelandclinic.org URL, and "Comprehensive
  // Care Center" the same way on browardhealth.org. Only the host says what
  // the business actually is, and a system buys through central procurement.
  const cases = [
    ['Sports Medicine Center', 'https://my.clevelandclinic.org/locations/directions/240-sports-health-center'],
    ['Comprehensive Care Center', 'https://www.browardhealth.org/locations/comprehensive-care-center'],
    ['Bascom Palmer Eye Institute', 'https://umiamihealth.org/en/locations/bascom-palmer-eye-institute-naples']
  ];
  for (const [name, website] of cases) {
    const result = clinicRelevance({ name, website, category: 'clinic' });
    assert.equal(result.tier, 'exclude', `${name} is a hospital system`);
  }
});

test('an independent practice on its own domain is untouched by that rule', () => {
  // The guard on the guard again: a domain deny list must not start refusing
  // the independent clinics this campaign exists to reach.
  for (const [name, website] of [
    ['Med Spa on 5th', 'https://www.medspaon5th.com/'],
    ['Sol Luna Aesthetics', 'https://www.sollunaderm.com'],
    ['Hamilton Aesthetics of the Palm Beaches', 'https://hamiltonpalmbeach.com/']
  ]) {
    assert.notEqual(clinicRelevance({ name, website, category: 'med-spa' }).tier, 'exclude', name);
  }
});

test('unrelated wellness businesses are excluded even with broad wellness signals', () => {
  const offTarget = [
    '50th & France Chiropractic & Wellness',
    'Magnolia Acupuncture & Integrative Wellness',
    'Roots Wellness Chiropractic Center',
    'Downtown Yoga Studio & Wellness',
    'Fitness Studio and Recovery'
  ];
  for (const name of offTarget) {
    const r = clinicRelevance({ name, website: 'https://example.com', category: 'clinic' });
    assert.equal(r.tier, 'exclude', `${name}: ${r.reasons.join(' ')}`);
  }
});

test('clear medical supply targets remain high fit', () => {
  for (const name of ['Peak Hormone Replacement Clinic', 'Clearwater Medical Spa', 'Longevity Peptide Research Lab']) {
    assert.equal(clinicRelevance({ name, category: 'clinic' }).tier, 'high', name);
  }
});

// Dec 12: physio, chiro, massage and counselling clinics got 162 sends between
// Dec 7 and Dec 11 and no interested reply; the owner dropped them from the
// daily send, keeping chiro clinics that offer hormone care.
test('physio, chiro, massage and counselling clinics are dropped', () => {
  for (const business of [
    { name: 'Avenue Physio', category: 'clinic' },
    { name: 'Physiothérapie Solution Active Verdun', category: 'clinic' },
    { name: 'Axiom Chiro', category: 'clinic' },
    { name: 'Cabbagetown Chiropratic & Massage Clinic', category: 'clinic' },
    { name: 'Clinique chiropratique Monkland', category: 'clinic' },
    { name: 'Massage Works', category: 'clinic' },
    { name: 'Curio Counselling', category: 'clinic' },
    { name: 'Clinique Dr Bita Inc., Psychologues', category: 'clinic' },
    { name: 'Ascent Health & Sport Therapy', category: 'clinic', osmTag: 'healthcare=physiotherapist' },
    { name: 'Berri Healthy', category: 'clinic', osmTag: 'healthcare=alternative', speciality: 'massage_therapy' },
    { name: 'Recovery Wellness Physio', category: 'clinic' }
  ]) {
    assert.equal(clinicRelevance(business).tier, 'exclude', `${business.name} should be dropped`);
  }
});

test('a chiro clinic that offers hormone care is kept', () => {
  const byName = clinicRelevance({ name: 'Summit Chiropractic & Hormone Center', category: 'clinic' });
  assert.equal(byName.tier, 'high');
  const bySite = clinicRelevance({ name: 'Axiom Chiro', category: 'clinic', siteSignals: ['hormone', 'functional medicine'] });
  assert.equal(bySite.tier, 'high');
  assert.match(bySite.reasons[0], /hormone care/);
  // The exception is chiro only.
  assert.equal(clinicRelevance({ name: 'Avenue Physio', category: 'clinic', siteSignals: ['hormone'] }).tier, 'exclude');
});

test('physiology and a named med spa are not caught by the practice-type rule', () => {
  assert.equal(clinicRelevance({ name: 'Optimal Physiology Hormone Clinic', category: 'clinic' }).tier, 'high');
  assert.equal(clinicRelevance({ name: 'Bliss Med Spa & Massage', category: 'med-spa' }).tier, 'high');
  assert.equal(clinicRelevance({ name: 'Britannia Medical Clinic', category: 'clinic' }).tier, 'medium');
});
