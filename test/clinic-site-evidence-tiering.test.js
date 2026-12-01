'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { clinicRelevanceWithEvidence } = require('../lib/contacts/clinic-targeting');
const { qualifyClinicProspect } = require('../lib/outreach/clinic-qualification');

const generic = { name: 'Next Health', website: 'https://nexthealth.example/', category: 'clinic' };

test('a generically named clinic stays medium without the owner switch, and says what it would take', () => {
  const r = clinicRelevanceWithEvidence(generic, { siteSignals: ['hormone', 'iv therapy'] });
  assert.equal(r.tier, 'medium');
  assert.match(r.reasons.join(' '), /CLINIC_SITE_EVIDENCE_TIERING/);
});

test('with the switch on, two site services including a core one make it high', () => {
  const r = clinicRelevanceWithEvidence(generic, { siteSignals: ['hormone', 'iv therapy'], useSiteEvidence: true });
  assert.equal(r.tier, 'high');
  assert.match(r.evidence, /own website lists hormone, iv therapy/);
});

test('broad words alone are not enough', () => {
  for (const siteSignals of [['aesthetics', 'functional medicine'], ['peptides'], []]) {
    assert.equal(clinicRelevanceWithEvidence(generic, { siteSignals, useSiteEvidence: true }).tier, 'medium', siteSignals.join('+'));
  }
});

test('a target speciality tag counts as evidence', () => {
  const r = clinicRelevanceWithEvidence({ ...generic, speciality: 'dermatology;plastic_surgery' }, { siteSignals: ['aesthetics'], useSiteEvidence: true });
  assert.equal(clinicRelevanceWithEvidence({ ...generic, speciality: 'plastic_surgery' }, { useSiteEvidence: true }).tier, 'medium', 'a tag alone is not enough');
  assert.equal(r.tier, 'high');
});

test('excluded specialities and physio practices are excluded whatever the site says, switch on or off', () => {
  for (const useSiteEvidence of [false, true]) {
    for (const speciality of ['chiropractic', 'acupuncture;massage', 'traditional_chinese_medicine', 'abortion', 'physiatry;applied_kinesiology']) {
      const r = clinicRelevanceWithEvidence({ ...generic, speciality }, { siteSignals: ['hormone', 'peptides', 'iv therapy'], useSiteEvidence });
      assert.equal(r.tier, 'exclude', speciality);
    }
    const physio = clinicRelevanceWithEvidence({ ...generic, name: 'ReBounce Physio' }, { siteSignals: ['hormone', 'weight loss'], useSiteEvidence });
    assert.equal(physio.tier, 'exclude');
  }
});

test('name exclusions still win over site evidence', () => {
  const r = clinicRelevanceWithEvidence({ ...generic, name: 'Sunrise Fertility Clinic' }, { siteSignals: ['hormone', 'peptides'], useSiteEvidence: true });
  assert.equal(r.tier, 'exclude');
});

test('qualification reads the switch from env and the signals from enrichment', () => {
  const prospect = {
    stage: 'discovered', status: 'active', createdAt: '2026-11-28T00:00:00Z',
    business: { name: 'Next Health', website: 'https://nexthealth.example/', niche: 'clinic', sourceRef: 'node/1' },
    contact: { email: 'hello@nexthealth.example' },
    enrichment: { siteSignals: ['hormone', 'peptides', 'iv therapy'] },
  };
  const off = qualifyClinicProspect(prospect, {}, { env: {} });
  assert.equal(off.checks.eligibility.passed, false);
  const on = qualifyClinicProspect(prospect, {}, { env: { CLINIC_SITE_EVIDENCE_TIERING: 'true' } });
  assert.equal(on.checks.eligibility.passed, true);
  assert.match(on.checks.eligibility.evidence, /own website lists/);
});

test('send priority puts weight-loss and hormone clinics ahead of aesthetics-only ones', () => {
  const { sendPriority } = require('../lib/contacts/clinic-targeting');
  const weight = { enrichment: { siteSignals: ['weight loss', 'hormone'] } };
  const aesthetic = { enrichment: { siteSignals: ['aesthetics'] } };
  const none = {};
  const order = [none, aesthetic, weight].sort((a, b) => sendPriority(b) - sendPriority(a));
  assert.deepEqual(order, [weight, aesthetic, none]);
});
