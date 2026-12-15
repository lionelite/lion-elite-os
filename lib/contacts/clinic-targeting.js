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
  // Chiropractic moved to LOW_FIT_PRACTICES (Dec 12) so a chiro clinic that
  // offers hormone care can still be reached.
  'acupuncture', 'acupunctur', 'massage therapy',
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

// Practice types the owner dropped from the daily send (Dec 12, after the
// Dec 7-11 sends: 162 to physio, chiro, massage and counselling clinics, 0
// interested). Matched on name and website like NEVER_TARGET, and also on the
// OSM tag and speciality, because "Axiom Chiro" and "Avenue Physio" passed
// the name rules as medium-fit clinics. French spellings are covered by the
// prefixes ("physiothérapie", "chiropratique", "psychologues").
const LOW_FIT_PRACTICES = Object.freeze({
  physio: Object.freeze(['physio', 'physical therap', 'kinesiolog', 'kinésiolog']),
  chiro: Object.freeze(['chiro']),
  massage: Object.freeze(['massage', 'massoth']),
  counselling: Object.freeze(['counsel', 'psycholog', 'psychotherap'])
});

const LOW_FIT_OSM = Object.freeze({
  physio: Object.freeze(['physiotherapist', 'physiotherapy', 'physical_therapy']),
  chiro: Object.freeze(['chiropractic', 'chiropractor']),
  massage: Object.freeze(['massage', 'massage_therapy']),
  counselling: Object.freeze(['counselling', 'counseling', 'psychotherapist', 'psychotherapy', 'psychologist', 'psychology'])
});

// The one exception the owner kept: a chiro clinic that offers hormone care.
// Evidence is the name, website or the signals the site crawl found on the
// practice's own pages (lib/discovery/clinic-site-crawl.js).
const HORMONE_CARE = Object.freeze([
  'hormone', 'hrt', 'bhrt', 'trt', 'testosterone', 'low t', "men's health", 'mens health'
]);

// A physio, massage or counselling name next to a named medical-aesthetic
// practice ("Bliss Med Spa & Massage") is that practice, which this campaign
// wants. Chiro keeps only the hormone-care exception the owner named.
const CLINICAL_PRACTICE = Object.freeze([
  'med spa', 'medspa', 'med-spa', 'medi spa', 'medispa', 'medical spa',
  'aesthetic', 'aesthetics', 'plastic surgery', 'cosmetic surgery', 'dermatolog'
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
  'nationwidechildrens.org', 'floridamedicalclinic.com', 'aspirehealthpartners.com'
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

function osmValues(business = {}) {
  const tag = String(business.osmTag || '').toLowerCase();
  const value = tag.includes('=') ? tag.split('=').pop() : tag;
  return String(business.speciality || '').toLowerCase().split(/[;,]/)
    .map(v => v.trim()).filter(Boolean).concat(value ? [value] : []);
}

/** Which dropped practice type a business is, or null. */
function lowFitPractice(business = {}, text = haystack(business)) {
  const osm = osmValues(business);
  // "physiology" is not physiotherapy: a hormone clinic can be called
  // "Optimal Physiology".
  const plain = text.replace(/\bphysiolog\w*/g, ' ');
  for (const [kind, terms] of Object.entries(LOW_FIT_PRACTICES)) {
    if (matched(plain, terms).length) return kind;
    if (osm.some(v => LOW_FIT_OSM[kind].includes(v))) return kind;
  }
  return null;
}

/** The hormone-care term found for a business, or null. */
function hormoneCareEvidence(business = {}, text = haystack(business)) {
  const found = matched(text, HORMONE_CARE);
  if (found.length) return found[0];
  const site = (Array.isArray(business.siteSignals) ? business.siteSignals : [])
    .map(s => normalisePunctuation(s).toLowerCase()).join(' | ');
  const fromSite = matched(site, HORMONE_CARE);
  return fromSite.length ? fromSite[0] : null;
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

  // Dropped practice types (Dec 12). A physio, massage or counselling name next
  // to a named medical-aesthetic practice falls through to the usual rules; a
  // chiro clinic is kept only when it offers hormone care.
  const lowFit = lowFitPractice(business, text);
  if (lowFit && !(lowFit !== 'chiro' && matched(text, CLINICAL_PRACTICE).length)) {
    const hormone = lowFit === 'chiro' ? hormoneCareEvidence(business, text) : null;
    if (hormone) {
      return {
        tier: 'high',
        reasons: [`Chiropractic practice that offers hormone care (${hormone}).`],
        signals: [hormone]
      };
    }
    return {
      tier: 'exclude',
      reasons: [`Practice type dropped from the daily send (${lowFit}).`],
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

/** Rank order for sorting a list so a human works the best rows first. */
const TIER_ORDER = Object.freeze({ high: 0, medium: 1, low: 2, exclude: 3 });

module.exports = {
  STRONG_SIGNALS,
  INSTITUTIONAL_DOMAINS,
  HEALTH_SYSTEM_DOMAINS,
  NEVER_TARGET,
  WRONG_TRADE,
  MEDICAL_CATEGORIES,
  LOW_FIT_PRACTICES,
  LOW_FIT_OSM,
  HORMONE_CARE,
  TIER_ORDER,
  clinicRelevance,
  lowFitPractice,
  hormoneCareEvidence
};
