'use strict';

// Is this business a plausible buyer of research-grade peptides?
//
// The discovery categories are OSM tags, and they are far too broad for this
// campaign. `shop=beauty` covers med spas and nail bars equally, and
// `amenity=clinic` covers aesthetics practices, urgent care, dialysis centres
// and an abortion provider — all four turned up in the first harvested list.
//
// That matters for three reasons, in order of how much they cost:
//
//   1. Sending Research-Use-Only peptide supply copy to an abortion clinic, a
//      paediatric practice or a veterinary office is not a wasted send, it is
//      an incident. Some of these exclusions exist so that never happens.
//   2. A nail bar will not reply, and a list padded with rows nobody converts
//      makes every downstream rate look worse than it is, which is how a
//      working campaign gets killed for underperforming.
//   3. Bounces and complaints from irrelevant recipients are what move a
//      sending domain's reputation, and reputation is shared across every
//      campaign the domain sends.
//
// Classification is by name and OSM category, deterministic and offline. It is
// a filter on who is worth a human's attention, not a judgement about any
// business — so it returns a tier and the reason, and `low` is kept rather than
// discarded, because a generically-named clinic may still be the right target
// and a person can tell in one look at the website.

// Practices whose core business is or adjoins injectable/infusion/hormone or
// longevity work — the ones an RUO peptide supplier is actually calling on.
const STRONG_SIGNALS = Object.freeze([
  'med spa', 'medspa', 'med-spa', 'medi spa', 'medispa', 'medical spa',
  'aesthetic', 'aesthetics', 'esthetic',
  'wellness', 'wellbeing', 'well-being',
  'anti-aging', 'anti aging', 'antiaging', 'age management',
  'rejuven', 'revitali', 'vitality', 'longevity', 'regenerative',
  'hormone', 'hrt', 'trt', 'testosterone', 'endocrin',
  'iv ', 'iv-', 'infusion', 'hydration', 'drip',
  'peptide', 'stem cell', 'prp', 'biohack',
  'weight loss', 'weightloss', 'body sculpt', 'bodysculpt', 'contour',
  'functional medicine', 'integrative', 'concierge medicine',
  'dermatolog', 'derm', 'plastic surgery', 'cosmetic surgery',
  'rheumatolog', 'sports medicine', 'recovery', 'optimiz'
]);

// Names that put a business outside this campaign regardless of its OSM tag.
// The first group is a compliance and judgement matter, the second is fit.
const NEVER_TARGET = Object.freeze([
  // Wrong and potentially harmful to contact about peptide supply.
  'preterm', 'planned parenthood', 'abortion',
  // Pregnancy and prenatal services. "Community Pregnancy Clinics" came
  // through the live list tiered as a medium-fit target on the strength of a
  // bare `amenity=clinic` tag — the same class of error as Preterm, which was
  // already excluded by name while the category it belongs to was not.
  'pregnancy', 'prenatal', 'maternity', 'obstetric', 'midwif', 'doula',
  // Fertility and reproductive medicine. The live harvest tiered "The IVF
  // Center" and "Advanced Reproductive Specialists" as **high** fit, because
  // the pregnancy terms above do not contain the word a fertility clinic
  // actually uses. Same class of error as Preterm and Community Pregnancy
  // Clinics, and the same reason it matters: a research-peptide supply
  // introduction is the wrong letter to send a fertility practice.
  'ivf', 'fertility', 'reproductive', 'gynecolog', 'gynaecolog',
  'obgyn', 'ob/gyn', 'ob gyn', "women's center", 'womens center',
  "women's health", 'womens health',
  'paediatric', 'pediatric', 'children', 'childrens', 'kids',
  'veterinar', 'animal hospital', 'pet clinic',
  'dialysis', 'oncolog', 'cancer', 'hospice', 'palliative',
  // 'sobriety' is here because "Synergy Sobriety Solutions" matched none of
  // 'rehab', 'addiction' or 'detox' and came through as a medium-fit target.
  'psychiatr', 'behavioral health', 'behavioural health', 'mental health',
  'rehab', 'addiction', 'detox', 'sobriety',
  'plasma', 'blood bank', 'blood center',
  // Clinical settings with no purchasing relationship to this product.
  'urgent care', 'emergency', 'hospital', 'dental', 'dentist', 'orthodont',
  'optical', 'optometr', 'ophthalm', 'eye care', 'vision center',
  'imaging', 'radiolog', 'laborator', 'diagnostic',
  'student health', 'university health', 'campus health',
  // Occupational and regulatory medicine. An aviation medical examiner does
  // flight physicals; it buys nothing a research supplier sells.
  'aviator', 'aviation medic', 'flight physical', 'occupational health',
  'dot physical', 'workers comp',
  // These practices appeared in live RUO-supply sends despite not being
  // identifiable buyers. A generic "wellness" or "integrative" signal must
  // never override the practice's explicitly unrelated primary service.
  'chiropract', 'acupuncture', 'acupunctur', 'massage therapy',
  'yoga studio', 'pilates studio', 'fitness studio', 'fitness center',
  'gym', 'personal training',
  'free clinic', 'community health', 'public health',
  // Hospital systems and federally-qualified centres buy through procurement,
  // not from a research-supply introduction — and several turned up tiered as
  // medium on the strength of a bare "clinic" tag.
  'health center', 'health centre', 'health services', 'medical center',
  'medical centre', 'metrohealth', 'mercy health',
  // Ambulatory surgery centres and hospital specialty institutes buy through
  // procurement, not from a supplier introduction. Both shapes came through
  // the live harvest as medium on a bare `clinic` tag.
  'surgery center', 'surgery centre', 'surgical center', 'ambulatory surgery',
  'heart institute', 'cardiolog',
  // Therapy providers for developmental and behavioural conditions. Contacting
  // an autism services provider about peptide supply is the same category of
  // error as contacting a paediatric practice.
  'autism', 'aba therapy', 'childwise', 'developmental'
]);

// A university or government domain means a campus or public health service
// whatever the business is called. Checked on the website rather than the name,
// because "Wellness Center" reads as a perfect target until you see that its
// site is a .edu.
const INSTITUTIONAL_DOMAINS = Object.freeze(['.edu', '.gov', '.mil']);

// Hospital-system and academic-medical domains. These are checked on the
// website rather than the name because a system's location page is titled
// after the department, not the system: the live harvest tiered "Sports
// Medicine Center" as **high** fit on a `my.clevelandclinic.org` URL, and
// "Comprehensive Care Center" the same way on `browardhealth.org`. The name
// rules cannot catch those — only the host says what the business is.
//
// A hospital system buys through central procurement and supply contracts, so
// a research-supply introduction to one of its clinics reaches nobody who can
// act on it. The list is explicit rather than pattern-matched because guessing
// from a host would also catch the independent practices this campaign wants.
const HEALTH_SYSTEM_DOMAINS = Object.freeze([
  'clevelandclinic.org', 'browardhealth.org', 'umiamihealth.org',
  'orlandohealth.com', 'tgh.org', 'baptisthealth.net', 'adventhealth.com',
  'mayoclinic.org', 'moffitt.org', 'nicklauschildrens.org', 'memorialhealth.org',
  'jacksonhealth.org', 'leehealth.org', 'osumc.edu', 'ohiohealth.com',
  'nationwidechildrens.org', 'floridamedicalclinic.com', 'aspirehealthpartners.com',
  'honorhealth.com', 'bannerhealth.com', 'northwell.edu', 'nyulangone.org', 'mountsinai.org', 'hopkinsmedicine.org'
]);

// Beauty and personal-care trades that share the `shop=beauty` tag but do not
// buy research compounds.
const WRONG_TRADE = Object.freeze([
  'nail', 'manicure', 'pedicure',
  'hair', 'haircut', 'barber', 'braid', 'weave', 'extension', 'wig',
  'brow', 'eyebrow', 'lash', 'threading',
  'tan', 'tanning', 'spray tan',
  'wax', 'waxing', 'sugaring',
  'makeup', 'make-up', 'cosmetics store', 'beauty supply',
  'piercing', 'tattoo'
]);

// OSM categories that are medical by tag, so a bare name is still promising.
const MEDICAL_CATEGORIES = Object.freeze(['clinic', 'physiotherapy']);

// Name and website only — deliberately NOT the category.
//
// The OSM category string is literally "med-spa", so including it made
// text.includes('med-spa') true for every row in that category and tiered a
// nail bar as high fit on the strength of its own tag. The category is a
// separate, weaker signal and is consulted on its own below.
// Typographic punctuation is normalised to its ASCII form before matching.
// "Genesis Women’s Center at Healthpark" carries a curly apostrophe
// (U+2019), so it matched none of the terms written with a straight one and
// came through as a medium-fit target. Business names on OSM are full of
// smart quotes and en dashes, so any term containing an apostrophe was
// effectively unenforceable until this.
function normalisePunctuation(text) {
  return String(text || '')
    .replace(/[\u2018\u2019\u02BC\u02B9\u00B4`]/g, "'")
    .replace(/[\u201C\u201D]/g, '"')
    .replace(/[\u2010-\u2015\u2212]/g, '-');
}

function haystack(business = {}) {
  return normalisePunctuation(
    [business.name, business.website].filter(Boolean).join(' ')
  ).toLowerCase();
}

// A domain concatenates words, so "glowvitamedspa.com" contains no word
// boundary before "medspa" and word-boundary matching misses it — which
// dropped a genuine med spa from the list. Names get boundary matching to stop
// mid-word coincidences; domains get substring matching, where a coincidence is
// far less likely because the term has to appear in a registered name.
function domainText(business = {}) {
  return normalisePunctuation(business.website).toLowerCase();
}

// Match at a word start rather than anywhere in the string.
//
// Terms were written with a trailing space ('tan ', 'hair ') to stop `tan`
// firing inside `Titan`. That silently failed at the end of a string, so
// "Palm Beach Tan" tiered as a target. A leading word boundary does the job
// properly: it still matches plural and compound forms ("nails", "NailsLab")
// and still refuses a mid-word coincidence ("Titan", "chair").
function matched(text, list) {
  return list.filter(term => {
    const needle = term.trim();
    if (!needle) return false;
    if (/\s/.test(needle)) return text.includes(needle);
    return new RegExp(`\\b${needle.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`, 'i').test(text);
  });
}

/**
 * Tier a business for the RUO peptide-supply campaign.
 *
 * Returns { tier, reasons, signals } where tier is one of:
 *   high    — names injectable/hormone/longevity/aesthetic medicine work
 *   medium  — medical by OSM tag, name does not say what kind
 *   low     — in a target category but nothing indicates fit
 *   exclude — wrong trade, or a practice this campaign must not contact
 */
function clinicRelevance(business = {}) {
  const text = haystack(business);
  const category = String(business.category || '').toLowerCase();

  const website = String(business.website || '').toLowerCase();
  const institutional = INSTITUTIONAL_DOMAINS.find(suffix => website.includes(suffix));
  if (institutional) {
    return {
      tier: 'exclude',
      reasons: [`Institutional site (${institutional}) — a campus or public health service, not a private clinic.`],
      signals: []
    };
  }

  const healthSystem = HEALTH_SYSTEM_DOMAINS.find(domain => website.includes(domain));
  if (healthSystem) {
    return {
      tier: 'exclude',
      reasons: [`Hospital-system site (${healthSystem}) — buys through central procurement, not a supplier introduction.`],
      signals: []
    };
  }

  const never = matched(text, NEVER_TARGET);
  if (never.length) {
    return {
      tier: 'exclude',
      reasons: [`Not a target for peptide supply (${never[0]}).`],
      signals: []
    };
  }

  const domain = domainText(business);
  const signals = [...new Set([
    ...matched(String(business.name || '').toLowerCase(), STRONG_SIGNALS),
    ...STRONG_SIGNALS.filter(term => !/\s/.test(term.trim()) && domain.includes(term.trim()))
  ])];

  // A wrong-trade term only excludes when nothing indicates clinical work. A
  // "Laser & Aesthetics" that also offers waxing is still an aesthetics
  // practice; a business whose whole name is a nail bar is not.
  const wrongTrade = matched(text, WRONG_TRADE);
  if (wrongTrade.length && !signals.length) {
    return {
      tier: 'exclude',
      reasons: [`Beauty trade rather than a clinic (${wrongTrade[0].trim()}).`],
      signals: []
    };
  }

  if (signals.length) {
    return {
      tier: 'high',
      reasons: [`Names ${signals.slice(0, 3).join(', ')}.`],
      signals
    };
  }

  if (MEDICAL_CATEGORIES.includes(category)) {
    return {
      tier: 'medium',
      reasons: ['Medical by OSM tag; the name does not say what kind. Check the site before sending.'],
      signals: []
    };
  }

  return {
    tier: 'low',
    reasons: ['In a target category, but nothing in the name indicates fit.'],
    signals: []
  };
}

// --- Evidence from the clinic itself (OSM speciality tag, its own website) ---
//
// Name-only tiering leaves most real targets at `medium`: "Next Health",
// "Rebel Med Northwest" and "Modern Age" say nothing in their names, yet their
// own sites list hormones, IV therapy and peptides. By 2026-12-01, 664
// discovered clinics with business e-mails sat at medium and the campaign sent
// 0-3 a day for want of eligible supply.

// OSM `healthcare:speciality` values that put a practice outside this campaign
// whatever its name or site says. A chiropractor or acupuncturist whose site
// mentions "hormone balance" is still a chiropractor; the live list carried
// several. Applied always: it only ever removes targets.
const EXCLUDED_SPECIALITY_TERMS = Object.freeze([
  'chiropract', 'acupunct', 'massage', 'physiotherap', 'physiatr', 'kinesiolog',
  'traditional_chinese', 'reiki', 'aromatherap', 'homeopath', 'herbalis',
  'abortion', 'urgent', 'emergency', 'paediatric', 'pediatric', 'dentist', 'dental',
  'orthodont', 'oncolog', 'psychiatr', 'psycholog', 'ophthalm', 'optometr',
  'obstetric', 'gynaecolog', 'gynecolog', 'fertility', 'radiolog', 'nephrolog',
  'dialysis', 'veterinar', 'addiction', 'hospice', 'audiolog', 'podiatr', 'speech',
  'occupational', 'vaccination', 'blood'
]);

// Speciality tags that name exactly the practices this campaign calls on.
const TARGET_SPECIALITY_TERMS = Object.freeze([
  'plastic_surgery', 'dermatolog', 'endocrinolog', 'iv_infusion', 'iv_therapy', 'cosmetic', 'aesthetic',
  'anti_aging', 'weight_loss', 'weight_management', 'medical_spa', 'longevity', 'regenerative', 'hormone'
]);

// Service signals the discovery crawl reads off a clinic's own pages
// (lib/discovery/clinic-site-crawl.js SERVICE_SIGNALS). "aesthetics" and
// "functional medicine" are broad words many practices use loosely, so at least
// one of these core services must be among them.
const CORE_SITE_SIGNALS = Object.freeze(['peptides', 'hormone', 'weight loss', 'iv therapy', 'regenerative', 'longevity']);
const MIN_SITE_SIGNALS = 2;

function specialityTerms(speciality) {
  return String(speciality || '').toLowerCase();
}

/**
 * Tier with the clinic's own evidence as well as its name.
 *
 * @param business { name, website, category, speciality }
 * @param options.siteSignals  services the crawl found on the clinic's own site
 * @param options.useSiteEvidence  may site/speciality evidence raise `medium` to `high`?
 *   This widens who receives unattended sends, so it is the owner's switch
 *   (CLINIC_SITE_EVIDENCE_TIERING), off by default. Speciality exclusions apply
 *   either way, because they only remove targets.
 */
function clinicRelevanceWithEvidence(business = {}, { siteSignals = [], useSiteEvidence = false } = {}) {
  const base = clinicRelevance(business);
  if (base.tier === 'exclude') return { ...base, evidence: null };

  const spec = specialityTerms(business.speciality);
  const badSpec = EXCLUDED_SPECIALITY_TERMS.find(t => spec.includes(t));
  if (badSpec) {
    return { tier: 'exclude', reasons: [`OSM speciality "${business.speciality}" is outside this campaign.`], signals: [], evidence: null };
  }
  // Physiotherapy is a MEDICAL_CATEGORIES entry so it is never excluded by
  // tag, but a physio practice is not a buyer; its name says so.
  if (/\bphysio|physical\s+therap|\bdiabetes\b/i.test(String(business.name || ''))) {
    return { tier: 'exclude', reasons: ['Physiotherapy or diabetes-care practice by name.'], signals: [], evidence: null };
  }

  if (base.tier !== 'medium') return { ...base, evidence: null };

  const site = [...new Set((Array.isArray(siteSignals) ? siteSignals : []).map(s => String(s).toLowerCase()))];
  const core = site.filter(s => CORE_SITE_SIGNALS.includes(s));
  const goodSpec = TARGET_SPECIALITY_TERMS.find(t => spec.includes(t));
  const siteQualifies = site.length >= MIN_SITE_SIGNALS && core.length >= 1;
  // A speciality tag alone is a volunteer's label; it counts only alongside at
  // least one service the clinic's own site actually lists.
  const qualifies = siteQualifies || (Boolean(goodSpec) && site.length >= 1);
  const evidence = qualifies
    ? (siteQualifies ? `Its own website lists ${site.slice(0, 4).join(', ')}.` : `OSM speciality ${business.speciality}.`)
    : null;
  if (!qualifies) return { ...base, evidence: null };
  if (!useSiteEvidence) {
    return { ...base, evidence, reasons: [...base.reasons, `Would qualify on evidence (${evidence}) if CLINIC_SITE_EVIDENCE_TIERING were on.`] };
  }
  return { tier: 'high', reasons: [`Evidence: ${evidence}`], signals: site, evidence };
}

// Send-order priority among clinics that already qualify. It never makes a
// clinic eligible; it decides who goes first when supply exceeds the daily cap.
// Evidence: in a 242,750-email med-aesthetics program (Understory/PatientNow,
// 2025-26), "weight and wellness" leads produced 2.0 interested practices per
// 1,000 contacted against 0.8 for generic med-spa scrapes.
const PRIORITY_WEIGHTS = Object.freeze({
  'weight loss': 3, hormone: 3, peptides: 3, 'iv therapy': 2, longevity: 2, regenerative: 2,
  'functional medicine': 1, aesthetics: 1
});

function sendPriority(prospect = {}) {
  const signals = (prospect.enrichment && Array.isArray(prospect.enrichment.siteSignals)) ? prospect.enrichment.siteSignals : [];
  return [...new Set(signals.map(s => String(s).toLowerCase()))].reduce((n, s) => n + (PRIORITY_WEIGHTS[s] || 0), 0);
}

/** Rank order for sorting a list so a human works the best rows first. */
const TIER_ORDER = Object.freeze({ high: 0, medium: 1, low: 2, exclude: 3 });

module.exports = {
  STRONG_SIGNALS,
  INSTITUTIONAL_DOMAINS,
  HEALTH_SYSTEM_DOMAINS,
  NEVER_TARGET,
  WRONG_TRADE,
  MEDICAL_CATEGORIES,
  TIER_ORDER,
  EXCLUDED_SPECIALITY_TERMS,
  TARGET_SPECIALITY_TERMS,
  CORE_SITE_SIGNALS,
  clinicRelevance,
  clinicRelevanceWithEvidence,
  sendPriority
};
