'use strict';

/**
 * Clinic "nuclear method" cadence: every channel at once, around the e-mail
 * sequence that already runs unattended.
 *
 * Source: Tim Chao, "importance of outreach" (owner-supplied TikTok, 2026-12-08,
 * knowledge/video-lessons/2026-12-08-tim-chao-nuclear-method.md). The tactic is
 * to stop relying on one channel and hit LinkedIn, e-mail, SMS, phones, ads and
 * referral partners together, plus content and free demo audits. On 2026-12-08
 * the live clinic pipeline had 826 clinics e-mailed and 2 replies, so a second
 * and third channel is the cheapest lift available.
 *
 * What this module does: for each clinic it plans dated touches across channels
 * and builds the words for each one. It is generation only. It holds no send
 * capability, so nothing here can reach a clinic by itself:
 *   - e-mail steps are owned by the existing pipeline (routes/clinic-outreach-cron.js);
 *     they appear here only so a caller sees the whole cadence in one place.
 *   - call steps are tasks for a person (the SDR), with a script.
 *   - LinkedIn steps are tasks for a person. Automated LinkedIn connection
 *     requests and DMs break the LinkedIn User Agreement (CLAUDE.md hard limit),
 *     so this builds a search link and the note to paste, never an automation.
 *   - SMS steps are emitted only for a clinic with a recorded prior express
 *     written consent (TCPA). Without one the step is returned as
 *     `blocked: 'no_sms_consent'` rather than dropped, so the plan shows why.
 *
 * All copy uses only the owner's five-point framework (save them money, highest
 * quality, 100% made in the USA, best prices in the industry, a long-lasting
 * relationship that works for both sides), is signed Lion Elite Wellness, and is
 * run through the fail-closed RUO validator. `approved: false` means do not use.
 */

const { validateContent, RESEARCH_DISCLAIMER_PHRASE } = require('../social/social-compliance');
const { segmentFor, cityFromMarket } = require('./clinic-supply-email');

const BRAND = 'Lion Elite Wellness';
const WEBSITE = 'https://lionelitewellness.com';
const DAY_MS = 24 * 60 * 60 * 1000;
const LINKEDIN_NOTE_LIMIT = 300; // LinkedIn's connection-note cap

/**
 * Day offsets from the first e-mail. E-mail days match the existing sequence
 * (0 / 3 / 7). Calls land the day after an e-mail, while it is still near the
 * top of the inbox; LinkedIn lands between them so each day has one touch.
 */
const CADENCE = Object.freeze([
  { day: 0, channel: 'email', step: 1, owner: 'pipeline', goal: 'intro + price-check offer' },
  { day: 1, channel: 'call', step: 1, owner: 'sdr', goal: 'reach the buyer, offer the free savings audit' },
  { day: 2, channel: 'linkedin', step: 1, owner: 'human', goal: 'connect with the owner or medical director' },
  { day: 3, channel: 'email', step: 2, owner: 'pipeline', goal: 'quality + price, no new ask' },
  { day: 4, channel: 'sms', step: 1, owner: 'human', goal: 'send the audit link (consented numbers only)' },
  { day: 5, channel: 'call', step: 2, owner: 'sdr', goal: 'second attempt, leave voicemail' },
  { day: 7, channel: 'email', step: 3, owner: 'pipeline', goal: 'close the loop' },
  { day: 8, channel: 'linkedin', step: 2, owner: 'human', goal: 'follow-up message once connected' },
  { day: 10, channel: 'call', step: 3, owner: 'sdr', goal: 'last call, ask for a referral if not a fit' },
]);

const clean = v => String(v || '').replace(/\s+/g, ' ').trim();

function hasSmsConsent(clinic = {}) {
  const c = clinic.smsConsent;
  if (c === true) return false; // a bare boolean carries no evidence; consent must be recorded
  return Boolean(c && typeof c === 'object' && c.granted === true && clean(c.at) && clean(c.source));
}

function checked(draft, { requireDisclaimer = true } = {}) {
  const text = [draft.subject, draft.body, draft.note, draft.message, draft.voicemail].filter(Boolean).join('\n\n');
  const compliance = validateContent({ text, complianceMode: 'research-only', requireDisclaimer });
  return { ...draft, compliance, approved: compliance.approved };
}

function context(clinic = {}) {
  const businessName = clean(clinic.businessName);
  if (!businessName) throw new Error('businessName is required.');
  const segment = segmentFor(clinic);
  const city = cityFromMarket(clinic.market || clinic.region || clinic.location);
  const contactName = clean(clinic.contactName);
  return { businessName, segment, city, contactName, where: city ? ` in ${city}` : '' };
}

// ---------- calls (SDR) ----------

function callScript(clinic, { step = 1 } = {}) {
  const { businessName, segment, where, contactName } = context(clinic);
  const ask = contactName ? `Hi, is ${contactName} available?` : `Hi, who handles ordering peptides for ${businessName}?`;
  const opener = `This is [your name] with ${BRAND}. We sent ${businessName} a note about saving money on the peptides you already buy.`;
  const pitch = `We work with ${segment.practice}${where}. We make the highest quality peptides, 100% made in the USA, at the best prices in the industry.`;
  const audit = `I'd like to do a free savings audit for you: tell me the products you order now and what you pay, and we'll send back a side-by-side with our price on each one. No cost and no obligation.`;
  const close = `What's the best e-mail to send the audit form to?`;
  const voicemail = `Hi, this is [your name] with ${BRAND}, for whoever orders peptides at ${businessName}. We'd like to save you money on the peptides you already buy, with the highest quality, 100% made in the USA. I'll e-mail you a free savings audit, or call us back at [callback number]. Thanks.`;

  const lines = step === 3
    ? [ask, opener, `I don't want to keep calling if this isn't a fit. Is anyone you know at another clinic who buys peptides and would want to save money? We look after referrals well.`, close]
    : [ask, opener, pitch, audit, close];

  return checked({
    channel: 'call',
    step,
    script: lines,
    body: `${lines.join('\n')}\n\nIf asked about use: everything we supply is labeled for ${RESEARCH_DISCLAIMER_PHRASE}.`,
    voicemail,
    objections: [
      { q: 'We already have a supplier.', a: `Most clinics do. The audit just shows what you'd pay with us on the same products, so you know if you're overpaying.` },
      { q: 'Send me something.', a: `Happy to. What's the best e-mail? I'll send the free savings audit form.` },
      { q: 'Not interested.', a: `Understood, I'll take ${businessName} off our list. Thanks for your time.` },
    ],
    logOutcomes: ['reached_buyer', 'audit_requested', 'voicemail', 'gatekeeper', 'wrong_number', 'not_interested', 'do_not_call'],
  }, { requireDisclaimer: true });
}

// ---------- LinkedIn (manual, a person sends) ----------

function linkedinSearchUrl(clinic) {
  const { businessName } = context(clinic);
  const q = `${businessName} owner OR "medical director" OR founder`;
  return `https://www.linkedin.com/search/results/people/?keywords=${encodeURIComponent(q)}`;
}

function linkedinDraft(clinic, { step = 1 } = {}) {
  const { businessName, segment, contactName } = context(clinic);
  const hi = contactName ? `Hi ${contactName.split(' ')[0]},` : 'Hi,';
  if (step === 1) {
    const note = `${hi} I work with ${segment.practice} on saving money on the peptides they already buy. ${BRAND}: highest quality, 100% made in the USA. Would be glad to connect.`;
    return checked({
      channel: 'linkedin',
      step,
      mode: 'manual',
      searchUrl: linkedinSearchUrl(clinic),
      note,
      noteLength: note.length,
      withinLimit: note.length <= LINKEDIN_NOTE_LIMIT,
    }, { requireDisclaimer: false });
  }
  const message = [
    `${hi} thanks for connecting.`,
    `We'd like to save ${businessName} money on the peptides you already buy. We make the highest quality peptides, 100% made in the USA, at the best prices in the industry.`,
    `We offer a free savings audit: send the products you order and what you pay, and we send back our price on each. Want me to send the form?`,
    `Everything we supply is labeled for ${RESEARCH_DISCLAIMER_PHRASE}.`,
  ].join('\n\n');
  return checked({ channel: 'linkedin', step, mode: 'manual', searchUrl: linkedinSearchUrl(clinic), message });
}

// ---------- SMS (consented numbers only) ----------

function smsDraft(clinic, { auditUrl } = {}) {
  if (!hasSmsConsent(clinic)) {
    return { channel: 'sms', step: 1, blocked: 'no_sms_consent', approved: false,
      reason: 'TCPA: texting needs a recorded prior express written consent (smsConsent {granted, at, source}). Capture it on the audit form or by e-mail reply.' };
  }
  const { businessName } = context(clinic);
  const link = clean(auditUrl) || WEBSITE;
  const body = `${BRAND}: here's the free savings audit for ${businessName}: ${link} . Highest quality peptides, 100% made in the USA. For ${RESEARCH_DISCLAIMER_PHRASE}. Reply STOP to opt out.`;
  return checked({ channel: 'sms', step: 1, body });
}

// ---------- planning ----------

/**
 * Plan every touch for one clinic from its first e-mail date.
 * @param {object} clinic  { id, businessName, market, phone, website, contactName, smsConsent, firstEmailAt, doNotCall }
 */
function planClinic(clinic, { auditUrl } = {}) {
  const start = new Date(clinic.firstEmailAt);
  if (Number.isNaN(start.getTime())) throw new Error('firstEmailAt is required.');
  const phone = clean(clinic.phone);
  return CADENCE.map((slot) => {
    const dueAt = new Date(start.getTime() + slot.day * DAY_MS).toISOString();
    const base = { clinicId: clinic.id || null, businessName: clean(clinic.businessName), day: slot.day, dueAt, channel: slot.channel, step: slot.step, owner: slot.owner, goal: slot.goal };
    if (slot.channel === 'email') return { ...base, handledBy: 'routes/clinic-outreach-cron.js', approved: true };
    if (slot.channel === 'call') {
      if (!phone) return { ...base, blocked: 'no_phone', approved: false };
      if (clinic.doNotCall) return { ...base, blocked: 'do_not_call', approved: false };
      return { ...base, phone, draft: callScript(clinic, { step: slot.step }) };
    }
    if (slot.channel === 'linkedin') return { ...base, draft: linkedinDraft(clinic, { step: slot.step }) };
    if (slot.channel === 'sms') {
      const draft = smsDraft(clinic, { auditUrl });
      return draft.blocked ? { ...base, blocked: draft.blocked, reason: draft.reason, approved: false } : { ...base, phone, draft };
    }
    return base;
  });
}

/**
 * The human task list for one day: calls, LinkedIn and consented SMS that are
 * due on `date` (New York day), skipping clinics that replied, opted out or are
 * suppressed. E-mail is excluded because the pipeline sends it.
 */
function dailyTasks(clinics, { now = new Date(), auditUrl, timeZone = 'America/New_York' } = {}) {
  const dayKey = d => new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date(d));
  const today = dayKey(now);
  const stop = new Set(['replied', 'suppressed', 'disqualified', 'meeting_booked', 'won', 'lost']);
  const tasks = [];
  for (const clinic of clinics) {
    if (stop.has(clean(clinic.stage)) || clinic.optedOut) continue;
    let plan;
    try { plan = planClinic(clinic, { auditUrl }); } catch { continue; }
    for (const t of plan) {
      if (t.channel === 'email' || t.blocked) continue;
      if (dayKey(t.dueAt) === today && t.draft && t.draft.approved) tasks.push(t);
    }
  }
  const order = { call: 0, sms: 1, linkedin: 2 };
  return tasks.sort((a, b) => order[a.channel] - order[b.channel] || a.businessName.localeCompare(b.businessName));
}

/**
 * Overdue catch-up: a clinic e-mailed before this cadence existed has missed its
 * day-1 call. Rather than skip it, return one call task per such clinic, oldest
 * first, capped so the SDR gets a workable list.
 */
function catchUpCalls(clinics, { now = new Date(), limit = 60 } = {}) {
  const stop = new Set(['replied', 'suppressed', 'disqualified', 'meeting_booked', 'won', 'lost']);
  return clinics
    .filter(c => !stop.has(clean(c.stage)) && !c.optedOut && !c.doNotCall && clean(c.phone) && clean(c.businessName))
    .filter(c => new Date(c.firstEmailAt).getTime() + DAY_MS <= now.getTime())
    .sort((a, b) => new Date(a.firstEmailAt) - new Date(b.firstEmailAt))
    .slice(0, limit)
    .map(c => ({ clinicId: c.id || null, businessName: clean(c.businessName), phone: clean(c.phone), channel: 'call', step: 1, owner: 'sdr', draft: callScript(c, { step: 1 }) }));
}

module.exports = { CADENCE, LINKEDIN_NOTE_LIMIT, hasSmsConsent, callScript, linkedinSearchUrl, linkedinDraft, smsDraft, planClinic, dailyTasks, catchUpCalls };
