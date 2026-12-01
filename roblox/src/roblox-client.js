'use strict';

// Read-only client for Roblox's public, unauthenticated discovery and catalog
// endpoints. It never logs in, never holds a cookie or API key, and never
// writes anything to Roblox: every call here is a GET a logged-out browser
// makes on roblox.com.
//
// `fetch` is injected so tests run offline against recorded responses.

const crypto = require('node:crypto');

const ENDPOINTS = {
  sortContent: 'https://apis.roblox.com/explore-api/v1/get-sort-content',
  games: 'https://games.roblox.com/v1/games',
  votes: 'https://games.roblox.com/v1/games/votes',
  gamePasses: (universeId) =>
    `https://apis.roblox.com/game-passes/v1/universes/${universeId}/game-passes`,
  developerProducts: (universeId) =>
    `https://apis.roblox.com/developer-products/v2/universes/${universeId}/developerproducts`,
};

// The four public charts worth reading. `top-earning` is the one that matters
// for profitability: Roblox itself ranks it by Robux spent in the last 7 days.
const SORTS = ['top-earning', 'top-playing-now', 'top-trending', 'up-and-coming'];

const BATCH_SIZE = 50; // games.roblox.com accepts up to 50 universe ids per call

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function createClient({
  fetchImpl = globalThis.fetch,
  minIntervalMs = 250,
  retries = 3,
  backoffMs = 1000,
  sessionId = crypto.randomUUID(),
  device = 'all',
  country = 'all',
} = {}) {
  if (typeof fetchImpl !== 'function') {
    throw new Error('createClient: no fetch implementation available');
  }

  let lastRequestAt = 0;

  async function getJson(url) {
    for (let attempt = 0; ; attempt += 1) {
      const wait = lastRequestAt + minIntervalMs - Date.now();
      if (wait > 0) await sleep(wait);
      lastRequestAt = Date.now();

      let res;
      try {
        res = await fetchImpl(url, { headers: { accept: 'application/json' } });
      } catch (err) {
        if (attempt >= retries) throw new Error(`GET ${url} failed: ${err.message}`);
        await sleep(backoffMs * 2 ** attempt);
        continue;
      }

      // 429 and 5xx are worth retrying; anything else is an answer.
      if ((res.status === 429 || res.status >= 500) && attempt < retries) {
        await sleep(backoffMs * 2 ** attempt);
        continue;
      }
      if (!res.ok) {
        const err = new Error(`GET ${url} returned HTTP ${res.status}`);
        err.status = res.status;
        throw err;
      }
      return res.json();
    }
  }

  /** One public chart, ranked as Roblox ranks it, across `pages` pages. */
  async function getSort(sortId, { pages = 1 } = {}) {
    const games = [];
    let pageToken = '';
    let meta = null;
    for (let page = 0; page < pages; page += 1) {
      const params = new URLSearchParams({ sessionId, sortId, device, country });
      if (pageToken) params.set('pageToken', pageToken);
      const body = await getJson(`${ENDPOINTS.sortContent}?${params}`);
      if (!meta) {
        meta = {
          sortId: body.sortId || sortId,
          displayName: body.sortDisplayName || sortId,
          definition: body.topicLayoutData?.infoText || null,
          appliedFilters: body.appliedFilters || null,
        };
      }
      for (const g of body.games || []) {
        games.push({
          universeId: g.universeId,
          rootPlaceId: g.rootPlaceId,
          name: g.name,
          playerCount: g.playerCount,
          upVotes: g.totalUpVotes,
          downVotes: g.totalDownVotes,
          isSponsored: Boolean(g.isSponsored),
          contentMaturity: g.contentMaturity || null,
          genreL1: g.genreL1 || null,
          rank: games.length + 1,
        });
      }
      pageToken = body.nextPageToken;
      if (!pageToken) break;
    }
    return { ...meta, games };
  }

  /** Full public details (genre, visits, favorites, created/updated) for many universes. */
  async function getGameDetails(universeIds) {
    const out = new Map();
    for (let i = 0; i < universeIds.length; i += BATCH_SIZE) {
      const batch = universeIds.slice(i, i + BATCH_SIZE);
      const body = await getJson(`${ENDPOINTS.games}?universeIds=${batch.join(',')}`);
      for (const g of body.data || []) out.set(g.id, g);
    }
    return out;
  }

  /** Every game pass on sale, with its price. Public on each game's store tab. */
  async function getGamePasses(universeId, { maxPages = 5 } = {}) {
    const passes = [];
    let pageToken = '';
    for (let page = 0; page < maxPages; page += 1) {
      const params = new URLSearchParams({ passView: 'Full', pageSize: '100' });
      if (pageToken) params.set('pageToken', pageToken);
      const body = await getJson(`${ENDPOINTS.gamePasses(universeId)}?${params}`);
      for (const p of body.gamePasses || []) {
        passes.push({
          id: p.id,
          name: p.displayName || p.name,
          description: p.displayDescription || '',
          price: typeof p.price === 'number' ? p.price : null,
          isForSale: Boolean(p.isForSale),
          created: p.created || null,
        });
      }
      pageToken = body.nextPageToken;
      if (!pageToken) break;
    }
    return passes;
  }

  /** Every developer product (repeatable purchases: currency packs, boosts, spins). */
  async function getDeveloperProducts(universeId, { maxPages = 5 } = {}) {
    const products = [];
    let cursor = '';
    for (let page = 0; page < maxPages; page += 1) {
      const params = new URLSearchParams({ limit: '50' });
      if (cursor) params.set('cursor', cursor);
      const body = await getJson(`${ENDPOINTS.developerProducts(universeId)}?${params}`);
      for (const p of body.developerProducts || []) {
        products.push({
          id: p.ProductId,
          name: p.displayName || p.Name,
          description: p.displayDescription || p.Description || '',
          price: typeof p.PriceInRobux === 'number' ? p.PriceInRobux : null,
          isForSale: Boolean(p.IsForSale),
        });
      }
      cursor = body.nextPageCursor || body.nextPageToken;
      if (!cursor || (body.developerProducts || []).length === 0) break;
    }
    return products;
  }

  return { getJson, getSort, getGameDetails, getGamePasses, getDeveloperProducts };
}

module.exports = { createClient, ENDPOINTS, SORTS, BATCH_SIZE };
