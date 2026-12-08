'use strict';

/**
 * Clinic referral partners: the "referral partners" leg of the nuclear method
 * (Tim Chao, 2026-12-08). Two groups bring clinics to us:
 *   1. clinics already buying (or that took the savings audit) refer other clinics;
 *   2. people who already advise many clinics refer their book: med spa
 *      consultants, aesthetic and clinic marketing agencies, practice-management
 *      consultants, and clinic equipment / supply reps who don't sell peptides.
 *
 * Generation only: it builds referral codes, links and the drafts to recruit
 * partners. It sends nothing, pays nothing and writes nothing. The reward is the
 * owner's decision; PROPOSED_TERMS is a starting point marked `ownerApproved: false`,
 * and every draft that states a reward says so via `termsApproved`.
 */

const crypto = require('crypto');
const { validateContent, RESEARCH_DISCLAIMER_PHRASE } = require('../social/social-compliance');

const STORE_URL = 'https://lionelitewellness.com';

const PROPOSED_TERMS = Object.freeze({
  ownerApproved: false,
  referrerReward: '10% store credit on every order the referred clinic places in its first 90 days',
  referredReward: 'a free savings audit and our best price on the first order',
  payoutRule: 'credit is earned only on paid, non-refunded orders',
});

const PARTNER_TYPES = Object.freeze([
  { id: 'clinic_customer', label: 'Clinics already buying from us', why: 'They know other clinic owners and have seen our quality and prices.' },
  { id: 'medspa_consultant', label: 'Med spa and aesthetics consultants', why: 'They set up and advise many clinics at once.' },
  { id: 'clinic_marketing_agency', label: 'Clinic and med spa marketing agencies', why: 'Each agency has a full book of clinic clients.' },
  { id: 'practice_management', label: 'Practice-management and billing consultants', why: 'Trusted on cost savings by the clinics they serve.' },
  { id: 'equipment_rep', label: 'Clinic equipment and supply reps (not peptides)', why: 'They visit clinics every week and sell something that does not compete with us.' },
]);

const clean = v => String(v || '').replace(/\s+/g, ' ').trim();

/** Short, stable, unguessable-enough code: readable prefix + hash of the partner id. */
function referralCode(partner = {}) {
  const id = clean(partner.id || partner.email || partner.name);
  if (!id) throw new Error('partner id, email or name is required.');
  const prefix = clean(partner.name).toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6) || 'LEW';
  const hash = crypto.createHash('sha256').update(id).digest('hex').slice(0, 5).toUpperCase();
  return `${prefix}-${hash}`;
}

function referralLink(partner, { base = STORE_URL } = {}) {
  const code = referralCode(partner);
  const params = new URLSearchParams({ ref: code, utm_source: 'referral', utm_medium: 'partner', utm_campaign: 'clinic_referral' });
  return { code, url: `${base}/?${params.toString()}` };
}

function checked(draft) {
  const compliance = validateContent({ text: `${draft.subject}\n\n${draft.body}`, complianceMode: 'research-only', requireDisclaimer: true });
  return { ...draft, compliance, approved: compliance.approved, termsApproved: PROPOSED_TERMS.ownerApproved };
}

/** Ask a clinic that buys from us (or took the audit) to refer another clinic. */
function customerReferralAsk(clinic = {}) {
  const businessName = clean(clinic.businessName);
  if (!businessName) throw new Error('businessName is required.');
  const { code, url } = referralLink({ id: clinic.id || businessName, name: businessName });
  const body = [
    `Hi ${businessName} team,`,
    `Thank you for working with Lion Elite Wellness. Do you know another clinic that should be saving money on the peptides it buys?`,
    `Send them your link: ${url} (code ${code}). They get ${PROPOSED_TERMS.referredReward}, and ${businessName} gets ${PROPOSED_TERMS.referrerReward}.`,
    `Same as you: the highest quality peptides, 100% made in the USA, at the best prices in the industry.`,
    `Everything we supply is labeled for ${RESEARCH_DISCLAIMER_PHRASE}.`,
    `Best,\nLion Elite Wellness\n${STORE_URL}`,
  ].join('\n\n');
  return checked({ kind: 'customer_referral', subject: `${businessName}: know a clinic that should be saving too?`, body, code, url });
}

/** Recruit someone who advises many clinics. */
function partnerInvite(partner = {}) {
  const name = clean(partner.name);
  if (!name) throw new Error('partner name is required.');
  const type = PARTNER_TYPES.find(t => t.id === partner.type) || PARTNER_TYPES[1];
  const { code, url } = referralLink({ id: partner.id || partner.email || name, name });
  const greeting = clean(partner.contactName) ? `Hi ${clean(partner.contactName).split(' ')[0]},` : `Hi ${name} team,`;
  const body = [
    greeting,
    `You work with a lot of clinics, so I'll keep this short. Lion Elite Wellness saves clinics money on the peptides they already buy: the highest quality, 100% made in the USA, at the best prices in the industry.`,
    `We'd like you as a referral partner. Your clinics get ${PROPOSED_TERMS.referredReward}, and you get ${PROPOSED_TERMS.referrerReward}. Your link is ready: ${url} (code ${code}).`,
    `We're after long-term partners where it works well for everyone. Would a 15-minute call this week work?`,
    `Everything we supply is labeled for ${RESEARCH_DISCLAIMER_PHRASE}.`,
    `Best,\nLion Elite Wellness\n${STORE_URL}`,
    `If this isn't a fit, reply "no thanks" and we won't contact you again.`,
  ].join('\n\n');
  return checked({ kind: 'partner_invite', partnerType: type.id, subject: `Referral partnership: ${name} + Lion Elite Wellness`, body, code, url });
}

/** Attribute a referred order and compute the credit owed (only on paid, non-refunded orders). */
function creditForOrder(order = {}, { rate = 0.10, windowDays = 90 } = {}) {
  const total = Number(order.total);
  if (!(total > 0) || order.status !== 'paid' || order.refunded) return { eligible: false, credit: 0, reason: 'not a paid, non-refunded order' };
  const first = new Date(order.referredFirstOrderAt || order.placedAt);
  const placed = new Date(order.placedAt);
  if (Number.isNaN(first.getTime()) || Number.isNaN(placed.getTime())) return { eligible: false, credit: 0, reason: 'missing dates' };
  if (placed - first > windowDays * 24 * 60 * 60 * 1000) return { eligible: false, credit: 0, reason: `outside the ${windowDays}-day window` };
  return { eligible: true, credit: Number((total * rate).toFixed(2)), reason: null };
}

module.exports = { PROPOSED_TERMS, PARTNER_TYPES, referralCode, referralLink, customerReferralAsk, partnerInvite, creditForOrder };
