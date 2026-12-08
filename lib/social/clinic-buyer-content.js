'use strict';

/**
 * Organic content aimed at clinic buyers: the "AI content / LinkedIn content /
 * putting yourself out there" leg of the nuclear method (Tim Chao, 2026-12-08).
 *
 * Paid ads are not an option for this product: lib/ads/ad-launch-plan.js refuses
 * research-only product ads on Meta, Google, TikTok and LinkedIn. Organic posts
 * from our own accounts are allowed (CLAUDE.md, owner amendment 2026-07-19:
 * own-content publishing only, no DMs/replies/engagement with others).
 *
 * Each piece is B2B (written to the person who buys peptides for a clinic), uses
 * only the owner's five-point framework, ends with one call to action (the free
 * savings audit), and is RUO-validated. Drafts only: publishing stays behind
 * SOCIAL_PUBLISH_ENABLED in the existing pipeline.
 */

const { validateContent, RESEARCH_DISCLAIMER_PHRASE } = require('./social-compliance');

const CTA = 'Comment "AUDIT" or message us for a free savings audit: send what you buy now, we send back our price on each product.';
const RUO = `All products are for ${RESEARCH_DISCLAIMER_PHRASE}.`;

/** Angle → hook + body. Each angle is one point of the owner's framework. */
const ANGLES = Object.freeze([
  { id: 'overpaying', hook: 'Most clinics are overpaying for the peptides they already buy.', body: 'Not because they chose a bad supplier, but because nobody ever checked. A side-by-side on your current order takes one e-mail.' },
  { id: 'made_in_usa', hook: '100% made in the USA. Here is why clinics ask us that first.', body: 'Clinics want to know where their supply comes from and who stands behind it. Every Lion Elite Wellness peptide is made in the USA, start to finish.' },
  { id: 'quality_and_price', hook: 'You should not have to pick between quality and price.', body: 'The highest quality peptides and the best prices in the industry can come from the same supplier. That is the whole idea behind Lion Elite Wellness.' },
  { id: 'savings_math', hook: 'What a clinic saves when it audits its peptide supply.', body: 'Take the five products you reorder most, multiply the difference per unit by a year of orders. That number is what an audit is for.' },
  { id: 'long_term', hook: 'We would rather keep one clinic for five years than win fifty for one order.', body: 'Long-lasting relationships that work for both sides: steady pricing, consistent quality and someone who picks up the phone.' },
  { id: 'switching', hook: 'Switching peptide suppliers is easier than clinics think.', body: 'Send your current order, get our price on each line, start with one product. No contract, no pressure.' },
  { id: 'behind_the_scenes', hook: 'How a Lion Elite Wellness order gets to a clinic.', body: 'Made in the USA, checked, packed and shipped. Show the process, not promises.' },
]);

const FORMATS = Object.freeze({
  linkedin_post: { platform: 'linkedin', maxChars: 3000 },
  short_video: { platform: 'tiktok', maxChars: 2200 },
});

function piece(angle, format) {
  const f = FORMATS[format];
  const text = format === 'short_video'
    ? [`[0-3s on screen] ${angle.hook}`, `[3-20s talking to camera] ${angle.body}`, `[20-30s] ${CTA}`, `[caption] ${RUO}`].join('\n')
    : [angle.hook, angle.body, CTA, RUO].join('\n\n');
  const compliance = validateContent({ text, complianceMode: 'research-only', requireDisclaimer: true });
  return { brand: 'wellness', audience: 'clinic_buyers', angle: angle.id, format, platform: f.platform, text, withinLimit: text.length <= f.maxChars, compliance, approved: compliance.approved && text.length <= f.maxChars };
}

/** A week of drafts: one LinkedIn post and one short video per day, rotating angles. */
function weekOfContent({ startIndex = 0 } = {}) {
  return Array.from({ length: 7 }, (_, i) => {
    const angle = ANGLES[(startIndex + i) % ANGLES.length];
    return { day: i + 1, pieces: [piece(angle, 'linkedin_post'), piece(angle, 'short_video')] };
  });
}

module.exports = { ANGLES, FORMATS, CTA, piece, weekOfContent };
