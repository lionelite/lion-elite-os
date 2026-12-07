'use strict';

// One discovery pass: find businesses, read the contact address they publish
// on their own site, store them as prospects.
//
// Kept separate from the worker so it can be exercised without Redis, and so
// the network, the enrichment and the store are all injectable.

const { fetchBusinessesByCategory } = require('./osm-source');
const { classifyContactKind } = require('../contacts/provider-ingest');

const CAMPAIGN_ID = 'osm-business-discovery';

/** Search areas, worked through one per run so no single pass is huge. */
// Search areas, worked one per run by rotation.
//
// These were three Ohio metros, and the live store shows why that mattered:
// every one of the 81 leads on record came from them, so a healthy Overpass
// still returned "found 32, already known 25" — the pipeline had run out of
// ground to cover and reported it as a quiet day. A working source with
// nowhere new to look produces exactly the same zero as a broken one.
//
// The Florida metros are where the campaigns actually sell: the med-spa
// research-supply campaign and the campaign-builder examples both target South
// Florida, and the storefront is Florida-facing. Ohio stays — the real-estate
// side works Cleveland, and the existing lead history is there.
//
// Every box is kept near a quarter-degree, well inside buildQuery's 2-degree
// guard. Tight boxes over a dense urban core are what Overpass answers
// quickly; a wide box over mostly water or farmland costs the same query and
// returns less.
// Metro search boxes, worked one per run on rotation.
//
// This was 8 Florida metros and 3 in Ohio, which capped the entire pipeline:
// no amount of enrichment or scoring can produce a prospect from a city that
// is never searched. The additions are the metros with the densest
// aesthetic, hormone and longevity practice populations in the US — and the
// store already proves demand outside the original list, since Arizona and
// Georgia clinics reached the contacted stage having arrived by other means.
//
// Boxes are kept tight around the practice districts rather than drawn around
// whole counties. Overpass cost scales with area, and a loose box spends the
// request budget on suburbs that hold nothing.
const DEFAULT_AREAS = Object.freeze([
  // Florida — the original eight, plus the Gulf and Treasure Coast gaps.
  { label: 'miami-fl', south: 25.70, west: -80.32, north: 25.95, east: -80.12 },
  { label: 'fort-lauderdale-fl', south: 26.05, west: -80.25, north: 26.25, east: -80.08 },
  { label: 'west-palm-beach-fl', south: 26.65, west: -80.14, north: 26.84, east: -80.02 },
  { label: 'boca-raton-fl', south: 26.32, west: -80.20, north: 26.44, east: -80.06 },
  { label: 'naples-fl', south: 26.08, west: -81.84, north: 26.28, east: -81.70 },
  { label: 'tampa-fl', south: 27.88, west: -82.56, north: 28.08, east: -82.38 },
  { label: 'orlando-fl', south: 28.44, west: -81.46, north: 28.62, east: -81.26 },
  { label: 'jacksonville-fl', south: 30.24, west: -81.76, north: 30.42, east: -81.54 },
  { label: 'sarasota-fl', south: 27.26, west: -82.58, north: 27.42, east: -82.44 },
  { label: 'fort-myers-fl', south: 26.52, west: -81.92, north: 26.68, east: -81.78 },
  { label: 'st-petersburg-fl', south: 27.72, west: -82.72, north: 27.88, east: -82.58 },
  { label: 'delray-boynton-fl', south: 26.44, west: -80.14, north: 26.58, east: -80.04 },
  // Ohio — the original three.
  { label: 'columbus-oh', south: 39.85, west: -83.15, north: 40.15, east: -82.80 },
  { label: 'cleveland-oh', south: 41.40, west: -81.85, north: 41.60, east: -81.55 },
  { label: 'cincinnati-oh', south: 39.05, west: -84.65, north: 39.25, east: -84.35 },
  // Arizona — the store already holds contacted clinics here.
  { label: 'scottsdale-az', south: 33.46, west: -111.98, north: 33.70, east: -111.84 },
  { label: 'phoenix-az', south: 33.42, west: -112.14, north: 33.58, east: -111.98 },
  // Texas.
  { label: 'dallas-tx', south: 32.74, west: -96.86, north: 32.92, east: -96.70 },
  { label: 'austin-tx', south: 30.22, west: -97.82, north: 30.42, east: -97.68 },
  { label: 'houston-tx', south: 29.70, west: -95.48, north: 29.82, east: -95.34 },
  // Southeast.
  { label: 'atlanta-ga', south: 33.74, west: -84.44, north: 33.90, east: -84.30 },
  { label: 'nashville-tn', south: 36.10, west: -86.86, north: 36.20, east: -86.74 },
  { label: 'charlotte-nc', south: 35.16, west: -80.90, north: 35.28, east: -80.76 },
  // West.
  { label: 'las-vegas-nv', south: 36.08, west: -115.30, north: 36.22, east: -115.12 },
  { label: 'newport-beach-ca', south: 33.58, west: -117.94, north: 33.70, east: -117.82 },
  { label: 'los-angeles-ca', south: 34.04, west: -118.46, north: 34.14, east: -118.32 },
  { label: 'san-diego-ca', south: 32.70, west: -117.26, north: 32.86, east: -117.12 },
  { label: 'denver-co', south: 39.68, west: -105.02, north: 39.78, east: -104.90 },
  // Northeast and Midwest.
  { label: 'chicago-il', south: 41.86, west: -87.70, north: 41.96, east: -87.58 },
  { label: 'manhattan-ny', south: 40.72, west: -74.01, north: 40.80, east: -73.94 },
  { label: 'northern-nj', south: 40.72, west: -74.12, north: 40.86, east: -74.00 }
,
  // Additional North American discovery markets (outreach eligibility checked separately).
  { label: 'seattle-wa', south: 47.51, west: -122.45, north: 47.71, east: -122.21 },
  { label: 'boston-ma', south: 42.26, west: -71.18, north: 42.46, east: -70.94 },
  { label: 'philadelphia-pa', south: 39.85, west: -75.28, north: 40.05, east: -75.04 },
  { label: 'san-francisco-ca', south: 37.67, west: -122.54, north: 37.87, east: -122.30 },
  { label: 'minneapolis-mn', south: 44.88, west: -93.39, north: 45.08, east: -93.15 },
  { label: 'detroit-mi', south: 42.23, west: -83.17, north: 42.43, east: -82.93 },
  { label: 'toronto-on-ca', south: 43.55, west: -79.50, north: 43.75, east: -79.26 },
  { label: 'vancouver-bc-ca', south: 49.18, west: -123.24, north: 49.38, east: -123.00 },
  { label: 'montreal-qc-ca', south: 45.40, west: -73.69, north: 45.60, east: -73.45 },
  { label: 'calgary-ab-ca', south: 50.95, west: -114.19, north: 51.15, east: -113.95 },
  { label: 'edmonton-ab-ca', south: 53.45, west: -113.61, north: 53.65, east: -113.37 },
  { label: 'ottawa-on-ca', south: 45.32, west: -75.82, north: 45.52, east: -75.58 },
  { label: 'winnipeg-mb-ca', south: 49.80, west: -97.26, north: 50.00, east: -97.02 },
  { label: 'quebec-city-qc-ca', south: 46.71, west: -71.33, north: 46.91, east: -71.09 },
  { label: 'mexico-city-mx', south: 19.33, west: -99.25, north: 19.53, east: -99.01 },
  { label: 'guadalajara-mx', south: 20.57, west: -103.47, north: 20.77, east: -103.23 },
  { label: 'monterrey-mx', south: 25.59, west: -100.44, north: 25.79, east: -100.20 },
  { label: 'tijuana-mx', south: 32.41, west: -117.16, north: 32.61, east: -116.92 },
  { label: 'cancun-mx', south: 21.06, west: -86.97, north: 21.26, east: -86.73 },
  // US expansion (2026-12-01): the original metros were re-walked until almost
  // nothing new turned up (0-11 stored a day from 2026-11-25), so supply ran dry.
  { label: 'san-antonio-tx', south: 29.33, west: -98.65, north: 29.57, east: -98.35 },
  { label: 'fort-worth-tx', south: 32.64, west: -97.50, north: 32.88, east: -97.20 },
  { label: 'plano-frisco-tx', south: 32.98, west: -96.93, north: 33.22, east: -96.63 },
  { label: 'the-woodlands-tx', south: 30.05, west: -95.62, north: 30.29, east: -95.32 },
  { label: 'salt-lake-city-ut', south: 40.58, west: -112.04, north: 40.82, east: -111.74 },
  { label: 'portland-or', south: 45.40, west: -122.81, north: 45.64, east: -122.51 },
  { label: 'sacramento-ca', south: 38.46, west: -121.60, north: 38.70, east: -121.30 },
  { label: 'san-jose-ca', south: 37.21, west: -122.05, north: 37.45, east: -121.75 },
  { label: 'palm-springs-ca', south: 33.66, west: -116.60, north: 33.90, east: -116.30 },
  { label: 'kansas-city-mo', south: 38.94, west: -94.73, north: 39.18, east: -94.43 },
  { label: 'st-louis-mo', south: 38.51, west: -90.45, north: 38.75, east: -90.15 },
  { label: 'indianapolis-in', south: 39.68, west: -86.30, north: 39.92, east: -86.00 },
  { label: 'pittsburgh-pa', south: 40.32, west: -80.13, north: 40.56, east: -79.83 },
  { label: 'raleigh-nc', south: 35.70, west: -78.83, north: 35.94, east: -78.53 },
  { label: 'charleston-sc', south: 32.69, west: -80.10, north: 32.93, east: -79.80 },
  { label: 'greenville-sc', south: 34.73, west: -82.54, north: 34.97, east: -82.24 },
  { label: 'savannah-ga', south: 31.94, west: -81.25, north: 32.18, east: -80.95 },
  { label: 'new-orleans-la', south: 29.84, west: -90.23, north: 30.08, east: -89.93 },
  { label: 'washington-dc', south: 38.79, west: -77.18, north: 39.03, east: -76.88 },
  { label: 'northern-virginia', south: 38.74, west: -77.42, north: 38.98, east: -77.12 },
  { label: 'baltimore-md', south: 39.19, west: -76.77, north: 39.43, east: -76.47 },
  { label: 'richmond-va', south: 37.43, west: -77.61, north: 37.67, east: -77.31 },
  { label: 'brooklyn-ny', south: 40.53, west: -74.10, north: 40.77, east: -73.80 },
  { label: 'long-island-ny', south: 40.62, west: -73.70, north: 40.86, east: -73.40 },
  { label: 'westchester-ny', south: 40.91, west: -73.92, north: 41.15, east: -73.62 },
  { label: 'tucson-az', south: 32.13, west: -111.07, north: 32.37, east: -110.77 },
  { label: 'albuquerque-nm', south: 34.98, west: -106.77, north: 35.22, east: -106.47 },
  { label: 'oklahoma-city-ok', south: 35.36, west: -97.67, north: 35.60, east: -97.37 },
  { label: 'tulsa-ok', south: 36.01, west: -96.09, north: 36.25, east: -95.79 },
  { label: 'omaha-ne', south: 41.14, west: -96.19, north: 41.38, east: -95.89 },
  { label: 'boise-id', south: 43.49, west: -116.37, north: 43.73, east: -116.07 },
  { label: 'milwaukee-wi', south: 42.93, west: -88.08, north: 43.17, east: -87.78 },
  { label: 'louisville-ky', south: 38.11, west: -85.85, north: 38.35, east: -85.55 },
  { label: 'memphis-tn', south: 35.00, west: -90.07, north: 35.24, east: -89.77 },
  { label: 'birmingham-al', south: 33.36, west: -86.93, north: 33.60, east: -86.63 },
  { label: 'honolulu-hi', south: 21.19, west: -157.99, north: 21.43, east: -157.69 },
  { label: 'boulder-co', south: 39.90, west: -105.41, north: 40.14, east: -105.11 }
]);

function pickArea(areas, index) {
  const list = areas.length ? areas : DEFAULT_AREAS;
  return list[Math.abs(Number(index) || 0) % list.length];
}

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

/**
 * @param {object} deps every side effect is injected
 * @param {number} deps.batchSize how many businesses to enrich and store
 * @param {number} deps.rotation which area to work this run
 */
async function runDiscovery({
  areas = DEFAULT_AREAS,
  categories,
  rotation = 0,
  batchSize = 25,
  enrichDelayMs = 1500,
  fetchImpl,
  requireWebsite = false,
  enrichEmail,
  saveProspect,
  // Called before a business is enriched. Returning true skips it entirely.
  // Checking for a known business at save time would be too late: enrichment
  // runs first, so a repeat run would re-scrape a small business's site for a
  // record we already hold. Defaults to skipping nothing, so existing callers
  // behave exactly as before.
  skipBusiness = () => false,
  // Where businesses come from. Defaults to Overpass; the HTTP outreach run
  // passes a source that falls back to Nominatim when Overpass is unreachable.
  fetchBusinessesImpl = fetchBusinessesByCategory,
  logger = console
} = {}) {
  const area = pickArea(areas, rotation);
  const summary = {
    campaign: CAMPAIGN_ID, area: area.label,
    found: 0, stored: 0, duplicates: 0, enriched: 0, skipped: 0,
    errors: [],
    // Which segments could not be reached this run. `found: 0` with an empty
    // list means the area really had nothing; `found: 0` with entries here
    // means we never looked. Reporting them as the same number is how a dead
    // pipeline stays invisible.
    unreachableCategories: [],
    // Addresses dropped for belonging to a person rather than a business.
    // Counted rather than silent: a sudden spike means the enrichment is
    // reading the wrong element on the page.
    personalEmailsRefused: 0,
    noEmail: 0
  };

  const { businesses, failures, source } = await fetchBusinessesImpl({ area, categories, fetchImpl, logger });
  summary.found = businesses.length;
  summary.source = source || 'openstreetmap-overpass';
  summary.unreachableCategories = failures;

  // Prefer listings we can actually reach: a website means an email may be
  // discoverable, which is what makes a prospect actionable.
  const ordered = businesses
    .filter(b => !requireWebsite || Boolean(b.website && String(b.website).trim()))
    .filter(b => { if (skipBusiness(b)) { summary.skipped += 1; return false; } return true; })
    .sort((a, b) => Number(Boolean(b.website)) - Number(Boolean(a.website)))
    .slice(0, batchSize);

  for (const business of ordered) {
    let email = business.email;

    if (!email && business.website && enrichEmail) {
      try {
        // One site at a time, spaced out. These are small businesses' servers.
        const found = await enrichEmail({ name: business.name, website: business.website, domain: business.website });
        const candidate = found?.email || found?.emails?.[0] || null;

        // A small business often lists the owner's personal Gmail as its only
        // contact address, and the live store proves it: one harvested
        // aesthetics business came through carrying brianfritze310@gmail.com.
        //
        // The root cause was not a missing check. lib/email-enrichment.js's
        // classifyEmail already returns `eligible: false` for exactly this
        // case — the caller took `found.email` and never read the verdict. So
        // the enrichment's own judgement is honoured first, and the contact
        // kind is checked second. A signal that is computed and ignored is
        // worse than no signal: it makes the pipeline look guarded.
        //
        // The phone and the listing are still worth having, so the record is
        // kept and only the address is dropped.
        const enrichmentVerdict = found?.classification || found?.classified || null;
        const enrichmentRefused = enrichmentVerdict ? enrichmentVerdict.eligible === false : false;
        const kind = classifyContactKind(candidate, business.website);

        if (enrichmentRefused || kind === 'personal_email') {
          email = null;
          summary.personalEmailsRefused += 1;
        } else {
          email = candidate;
          if (email) summary.enriched += 1;
        }
      } catch (error) {
        summary.errors.push({ business: business.name, stage: 'enrich', detail: error.message });
      }
      if (enrichDelayMs) await sleep(enrichDelayMs);
    }

    try {
      const result = await saveProspect({
        business: {
          name: business.name,
          displayName: business.name,
          website: business.website,
          phone: business.phone,
          address: business.address,
          region: area.label,
          niche: business.category,
          sourcePlatform: 'openstreetmap',
          sourceRef: business.sourceRef
        },
        contact: { email: email || null, phone: business.phone || null },
        campaignId: CAMPAIGN_ID,
        ownerId: 'discovery-worker'
      });
      if (result?.duplicate) summary.duplicates += 1;
      // The caller declined to store it (e.g. clinic outreach skips a site with
      // no published business e-mail). Counted, not stored.
      else if (result?.skipped) summary.noEmail += 1;
      else summary.stored += 1;
    } catch (error) {
      summary.errors.push({ business: business.name, stage: 'store', detail: error.message });
    }
  }

  logger.log?.(`[discovery] ${area.label}: found ${summary.found}, stored ${summary.stored}, dupes ${summary.duplicates}, skipped ${summary.skipped}, emails ${summary.enriched}, noEmail ${summary.noEmail}${summary.unreachableCategories.length ? `, unreachable ${summary.unreachableCategories.map(f => f.category).join('/')}` : ''}`);
  return summary;
}

module.exports = { CAMPAIGN_ID, DEFAULT_AREAS, runDiscovery, pickArea };
