'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const mc = require('../lib/outreach/clinic-multichannel');
const audit = require('../lib/outreach/clinic-savings-audit');
const referral = require('../lib/outreach/clinic-referral-program');
const content = require('../lib/social/clinic-buyer-content');
const { platformEligibility } = require('../lib/ads/ad-launch-plan');

const clinic = { id: 'c1', businessName: 'GlowVita', category: 'med-spa', market: 'miami-fl', phone: '+13055550100', firstEmailAt: '2026-12-01T14:00:00Z', stage: 'contacted' };

test('cadence covers every nuclear-method channel and keeps e-mail with the pipeline', () => {
  const channels = new Set(mc.CADENCE.map(s => s.channel));
  for (const c of ['email', 'call', 'linkedin', 'sms']) assert.ok(channels.has(c), c);
  const plan = mc.planClinic(clinic);
  assert.equal(plan.length, mc.CADENCE.length);
  for (const t of plan.filter(t => t.channel === 'email')) assert.equal(t.handledBy, 'routes/clinic-outreach-cron.js');
});

test('call scripts and LinkedIn copy are RUO-approved and use only the owner framework', () => {
  for (const step of [1, 2, 3]) {
    const s = mc.callScript(clinic, { step });
    assert.equal(s.approved, true, `call ${step}: ${JSON.stringify(s.compliance.blockers)}`);
    assert.match(s.body, /GlowVita/);
  }
  assert.match(mc.callScript(clinic).body, /100% made in the USA/);
  const note = mc.linkedinDraft(clinic, { step: 1 });
  assert.equal(note.approved, true);
  assert.equal(note.mode, 'manual');
  assert.ok(note.withinLimit, `note is ${note.noteLength} chars`);
  assert.match(note.searchUrl, /^https:\/\/www\.linkedin\.com\/search\/results\/people\//);
  assert.equal(mc.linkedinDraft(clinic, { step: 2 }).approved, true);
});

test('SMS is blocked without recorded written consent, including a bare true', () => {
  assert.equal(mc.smsDraft(clinic).blocked, 'no_sms_consent');
  assert.equal(mc.smsDraft({ ...clinic, smsConsent: true }).blocked, 'no_sms_consent');
  const ok = mc.smsDraft({ ...clinic, smsConsent: { granted: true, at: '2026-12-02T10:00:00Z', source: 'audit_form' } }, { auditUrl: 'https://example.com/audit' });
  assert.equal(ok.approved, true);
  assert.match(ok.body, /Reply STOP/);
});

test('calls are blocked with no phone or do-not-call; replied clinics get no tasks', () => {
  const noPhone = mc.planClinic({ ...clinic, phone: '' }).find(t => t.channel === 'call');
  assert.equal(noPhone.blocked, 'no_phone');
  const dnc = mc.planClinic({ ...clinic, doNotCall: true }).find(t => t.channel === 'call');
  assert.equal(dnc.blocked, 'do_not_call');
  const now = new Date('2026-12-02T15:00:00Z');
  assert.equal(mc.dailyTasks([clinic], { now }).length, 1);
  assert.equal(mc.dailyTasks([{ ...clinic, stage: 'replied' }], { now }).length, 0);
});

test('catch-up list returns oldest-first call tasks for clinics past day 1', () => {
  const older = { ...clinic, id: 'c0', businessName: 'Aurora Clinic', firstEmailAt: '2026-11-20T14:00:00Z' };
  const fresh = { ...clinic, id: 'c2', businessName: 'Fresh', firstEmailAt: '2026-12-07T14:00:00Z' };
  const list = mc.catchUpCalls([clinic, older, fresh], { now: new Date('2026-12-08T07:00:00Z') });
  assert.deepEqual(list.map(t => t.clinicId), ['c0', 'c1']);
});

test('savings audit prices only matched products and never guesses', () => {
  const priceList = [{ product: 'BPC-157', size: '10mg', unitPrice: 30 }];
  const r = audit.buildSavingsAudit({ businessName: 'GlowVita', lines: [
    { product: 'bpc157', size: '10 mg', quantity: 10, unitPrice: 45 },
    { product: 'Unknown Peptide', quantity: 2, unitPrice: 50 },
  ] }, { priceList });
  assert.equal(r.totalSaved, 150);
  assert.equal(r.rows[1].status, 'quote_to_follow');
  assert.equal(r.ready, true);
  assert.equal(r.approved, true, JSON.stringify(r.compliance.blockers));
  assert.match(r.body, /would save \$150\.00/);
});

test('the owner price list loads and real product names pass compliance', () => {
  const list = audit.loadPriceList();
  assert.equal(list.length, 59);
  for (const p of list) assert.ok(Math.abs(p.unitPrice * 10 - p.boxPrice) < 0.1, `${p.product} ${p.size}`);
  const products = [...new Set(list.map(p => p.product))];
  const r = audit.buildSavingsAudit({ businessName: 'GlowVita', lines: products.map(product => ({ product, quantity: 1, unitPrice: 999 })) });
  assert.equal(r.ready, true);
  assert.equal(r.approved, true, JSON.stringify(r.compliance.blockers));
});

test('a product sold in several sizes is not priced without a size', () => {
  const r = audit.buildSavingsAudit({ businessName: 'GlowVita', lines: [{ product: 'Tirzepatide', unitPrice: 50 }, { product: 'Epithalon', unitPrice: 20 }] });
  assert.equal(r.rows[0].status, 'quote_to_follow');
  assert.equal(r.rows[1].ourUnit, 11.41);
});

test('a per-box line is priced against our box price', () => {
  const r = audit.buildSavingsAudit({ businessName: 'GlowVita', lines: [{ product: 'BPC-157', size: '10 mg', unit: 'box', quantity: 2, unitPrice: 200 }] });
  assert.equal(r.rows[0].ourUnit, 140.4);
  assert.equal(r.totalSaved, 119.2);
  assert.match(r.body, /BPC-157 \(box of 10\)/);
});

test('COAs are attached only when a valid lab record exists', () => {
  const good = { productId: 'bpc157-10', productName: 'BPC-157', size: '10 mg', lot: 'L2611A', manufactureDate: '2026-11-01', retestDate: '2028-11-01',
    purityPercent: 99.2, purityMethod: 'HPLC', identityMethod: 'MS', appearance: 'white powder', storage: '-20C',
    lab: { name: 'Example Labs', independent: true, reportId: 'R-1', reportDate: '2026-11-05', reportUrl: 'https://lab.example/r-1' }, researchUseOnly: true };
  const weak = { ...good, productName: 'NAD+', size: '500 mg', purityPercent: 95 };
  const blank = require('../credentials/templates/peptide-coa.json');
  const fs = require('fs'); const os = require('os'); const path = require('path');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'coa-'));
  fs.writeFileSync(path.join(dir, 'a.json'), JSON.stringify(good));
  fs.writeFileSync(path.join(dir, 'b.json'), JSON.stringify(weak));
  fs.writeFileSync(path.join(dir, 'c.json'), JSON.stringify(blank));
  const coas = audit.loadCoas(dir, { now: new Date('2026-12-08') });
  assert.equal(coas.length, 1);
  const r = audit.buildSavingsAudit({ businessName: 'GlowVita', lines: [
    { product: 'BPC-157', size: '10 mg', quantity: 1, unitPrice: 25 },
    { product: 'NAD+', size: '500 mg', quantity: 1, unitPrice: 30 },
  ] }, { coas });
  assert.equal(r.rows[0].coa.lot, 'L2611A');
  assert.equal(r.rows[1].coa, null);
  assert.deepEqual(r.coaCoverage, { withCoa: 1, without: ['NAD+'] });
  assert.match(r.body, /COA: lot L2611A, 99\.2% purity by HPLC, independent lab Example Labs, report R-1/);
  assert.equal(r.approved, true, JSON.stringify(r.compliance.blockers));
});

test('savings audit is not ready with an empty price list', () => {
  const r = audit.buildSavingsAudit({ businessName: 'GlowVita', lines: [{ product: 'BPC-157', unitPrice: 45 }] }, { priceList: [] });
  assert.equal(r.ready, false);
  assert.equal(r.approved, false);
});

test('referral drafts are approved copy but terms stay owner-unapproved; credit only on paid orders', () => {
  const ask = referral.customerReferralAsk(clinic);
  assert.equal(ask.approved, true, JSON.stringify(ask.compliance.blockers));
  assert.equal(ask.termsApproved, false);
  assert.match(ask.url, /ref=GLOWVI-/);
  const inv = referral.partnerInvite({ name: 'Spa Growth Co', type: 'clinic_marketing_agency' });
  assert.equal(inv.approved, true, JSON.stringify(inv.compliance.blockers));
  assert.equal(referral.referralCode({ id: 'x', name: 'A' }), referral.referralCode({ id: 'x', name: 'A' }));
  assert.deepEqual(referral.creditForOrder({ total: 500, status: 'paid', placedAt: '2026-12-10', referredFirstOrderAt: '2026-12-01' }), { eligible: true, credit: 50, reason: null });
  assert.equal(referral.creditForOrder({ total: 500, status: 'paid', refunded: true, placedAt: '2026-12-10' }).eligible, false);
  assert.equal(referral.creditForOrder({ total: 500, status: 'paid', placedAt: '2027-04-10', referredFirstOrderAt: '2026-12-01' }).eligible, false);
});

test('a week of clinic-buyer content is fully RUO-approved', () => {
  const week = content.weekOfContent();
  assert.equal(week.length, 7);
  for (const d of week) for (const p of d.pieces) assert.equal(p.approved, true, `${p.angle}/${p.format}: ${JSON.stringify(p.compliance.blockers)}`);
});

test('research-only product ads stay ineligible on every paid platform, LinkedIn included', () => {
  for (const p of ['meta', 'google', 'tiktok', 'linkedin']) assert.equal(platformEligibility(p, 'research-only').eligible, false, p);
});
