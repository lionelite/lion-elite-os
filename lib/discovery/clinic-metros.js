'use strict';

/**
 * Search boxes for clinic discovery (scripts/discover-clinics.js).
 *
 * The first 50 are discovery-run.js's DEFAULT_AREAS: tight boxes over each
 * metro's core. By early December 2026 they were mined out. Every pass
 * searched all 50, found ~4,000 listings, and stored 0–3 new clinics, because
 * every clinic in those cores with a published business e-mail was already on
 * record.
 *
 * Aesthetic, hormone and weight-loss practices sit disproportionately in the
 * affluent suburbs around those cores (Plano, Alpharetta, Bellevue, Irvine,
 * Boca's western edge), which the core boxes never reached. The additions are
 * the suburb rings around the existing metros, plus US metros not searched at
 * all. Each box stays about 0.26° × 0.30°, the same size as the existing ones:
 * Overpass cost grows with area, and the public mirrors already shed some
 * requests at this size.
 *
 * Labels are stable ids. The service validates uploads against them and keeps
 * a last-searched date per label, so do not rename one.
 */

const { DEFAULT_AREAS } = require('./discovery-run');

/** Box of ±dLat/±dLon degrees around a center. */
function box(label, lat, lon, dLat = 0.13, dLon = 0.15) {
  const r = n => Math.round(n * 100) / 100;
  return { label, south: r(lat - dLat), west: r(lon - dLon), north: r(lat + dLat), east: r(lon + dLon) };
}

const ADDED_AREAS = Object.freeze([
  // Florida suburb rings and uncovered cities.
  box('kendall-coral-gables-fl', 25.68, -80.36),
  box('aventura-fl', 25.98, -80.16, 0.08, 0.1),
  box('weston-pembroke-pines-fl', 26.04, -80.37),
  box('coral-springs-parkland-fl', 26.29, -80.25),
  box('jupiter-palm-beach-gardens-fl', 26.88, -80.11),
  box('wellington-fl', 26.65, -80.27),
  box('winter-park-lake-mary-fl', 28.70, -81.33),
  box('kissimmee-fl', 28.30, -81.41),
  box('clearwater-fl', 27.97, -82.78),
  box('brandon-fl', 27.94, -82.29),
  box('lakeland-fl', 28.04, -81.95),
  box('gainesville-fl', 29.65, -82.33),
  box('tallahassee-fl', 30.44, -84.28),
  box('pensacola-fl', 30.44, -87.22),
  box('daytona-beach-fl', 29.21, -81.02),
  box('melbourne-fl', 28.08, -80.61),
  box('port-st-lucie-fl', 27.29, -80.35),
  box('bonita-estero-fl', 26.38, -81.80),
  // Texas.
  box('plano-frisco-tx', 33.07, -96.75),
  box('fort-worth-tx', 32.75, -97.33),
  box('southlake-grapevine-tx', 32.93, -97.12),
  box('arlington-tx', 32.70, -97.11),
  box('the-woodlands-tx', 30.17, -95.47),
  box('sugar-land-katy-tx', 29.65, -95.68),
  box('san-antonio-tx', 29.50, -98.50),
  box('round-rock-tx', 30.52, -97.68),
  // Arizona, Nevada, Utah, Colorado, New Mexico.
  box('mesa-gilbert-chandler-az', 33.35, -111.80),
  box('tucson-az', 32.25, -110.95),
  box('henderson-nv', 36.03, -115.02),
  box('summerlin-nv', 36.17, -115.36, 0.08, 0.08),
  box('reno-nv', 39.53, -119.81),
  box('salt-lake-city-ut', 40.70, -111.88),
  box('provo-lehi-ut', 40.35, -111.80),
  box('boulder-co', 40.02, -105.27),
  box('colorado-springs-co', 38.86, -104.80),
  box('denver-tech-center-co', 39.60, -104.90),
  box('albuquerque-nm', 35.10, -106.60),
  // California.
  box('irvine-ca', 33.68, -117.80),
  box('pasadena-ca', 34.15, -118.14),
  box('encino-sherman-oaks-ca', 34.16, -118.50),
  box('torrance-south-bay-ca', 33.84, -118.36),
  box('long-beach-ca', 33.80, -118.17),
  box('la-jolla-del-mar-ca', 32.90, -117.23),
  box('carlsbad-ca', 33.13, -117.30),
  box('palm-springs-ca', 33.80, -116.50),
  box('temecula-ca', 33.50, -117.15),
  box('riverside-ca', 33.95, -117.40),
  box('sacramento-ca', 38.58, -121.45),
  box('san-jose-ca', 37.33, -121.89),
  box('palo-alto-ca', 37.42, -122.12),
  box('walnut-creek-ca', 37.90, -122.06),
  box('fresno-ca', 36.78, -119.80),
  // Northwest and Hawaii.
  box('bellevue-kirkland-wa', 47.62, -122.18),
  box('portland-or', 45.52, -122.67),
  box('honolulu-hi', 21.30, -157.83),
  // Southeast.
  box('sandy-springs-ga', 33.97, -84.37, 0.07, 0.15),
  box('alpharetta-ga', 34.07, -84.29),
  box('marietta-ga', 33.95, -84.55),
  box('savannah-ga', 32.06, -81.10),
  box('raleigh-nc', 35.82, -78.65),
  box('durham-chapel-hill-nc', 35.97, -78.95),
  box('charleston-sc', 32.80, -79.95),
  box('greenville-sc', 34.85, -82.39),
  box('myrtle-beach-sc', 33.70, -78.90),
  box('brentwood-franklin-tn', 35.97, -86.80),
  box('knoxville-tn', 35.95, -83.95),
  box('memphis-tn', 35.10, -89.85),
  box('birmingham-al', 33.50, -86.78),
  box('new-orleans-la', 29.95, -90.07),
  box('louisville-ky', 38.25, -85.65),
  box('lexington-ky', 38.04, -84.50),
  // Midwest and plains.
  box('naperville-il', 41.77, -88.15),
  box('schaumburg-il', 42.04, -88.05),
  box('north-shore-il', 42.10, -87.75),
  box('indianapolis-carmel-in', 39.90, -86.12),
  box('overland-park-ks', 38.93, -94.65),
  box('st-louis-mo', 38.63, -90.35),
  box('milwaukee-wi', 43.05, -87.95),
  box('omaha-ne', 41.26, -96.05),
  box('grand-rapids-mi', 42.96, -85.66),
  box('ann-arbor-mi', 42.28, -83.74),
  box('troy-birmingham-mi', 42.55, -83.20),
  box('oklahoma-city-ok', 35.50, -97.55),
  box('tulsa-ok', 36.10, -95.95),
  // Northeast and mid-Atlantic.
  box('long-island-ny', 40.75, -73.55),
  box('westchester-ny', 41.03, -73.77),
  box('brooklyn-ny', 40.65, -73.95, 0.07, 0.08),
  box('short-hills-morristown-nj', 40.78, -74.42),
  box('princeton-nj', 40.35, -74.66),
  box('red-bank-nj', 40.35, -74.07),
  box('greenwich-stamford-ct', 41.06, -73.58),
  box('newton-wellesley-ma', 42.32, -71.25),
  box('main-line-pa', 40.03, -75.35),
  box('pittsburgh-pa', 40.44, -79.98),
  box('providence-ri', 41.82, -71.41),
  box('washington-dc', 38.90, -77.03, 0.08, 0.1),
  box('bethesda-md', 39.00, -77.10, 0.08, 0.1),
  box('tysons-mclean-va', 38.92, -77.25, 0.1, 0.12),
  box('baltimore-md', 39.30, -76.62)
]);

const CLINIC_AREAS = Object.freeze([...DEFAULT_AREAS, ...ADDED_AREAS]);

module.exports = { CLINIC_AREAS, ADDED_AREAS, box };
