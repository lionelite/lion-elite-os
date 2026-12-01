'use strict';

// Fixtures shaped exactly like the live Roblox responses recorded on
// 2026-12-01 (field names and nesting), with made-up games so tests never
// depend on who is charting this week.

const NOW = new Date('2026-12-01T12:00:00Z');
const daysAgo = (d) => new Date(NOW.getTime() - d * 86400000).toISOString();

function chartGame(universeId, name, { playing = 1000, up = 900, down = 100, genre = 'Simulation' } = {}) {
  return {
    universeId,
    rootPlaceId: universeId * 10,
    name,
    playerCount: playing,
    totalUpVotes: up,
    totalDownVotes: down,
    isSponsored: false,
    nativeAdData: '',
    minimumAge: 0,
    contentMaturity: 'minimal',
    genreL1: genre,
  };
}

function gameDetails(id, name, { genre = 'Simulation', sub = 'Tycoon', createdDaysAgo = 400, updatedDaysAgo = 1, description = '' } = {}) {
  return {
    id,
    rootPlaceId: id * 10,
    name,
    description,
    creator: { id: 1, name: 'Studio', type: 'Group', hasVerifiedBadge: true },
    playing: 1000,
    visits: 1_000_000,
    maxPlayers: 12,
    created: daysAgo(createdDaysAgo),
    updated: daysAgo(updatedDaysAgo),
    genre_l1: genre,
    genre_l2: sub,
    favoritedCount: 5000,
  };
}

function pass(id, name, price, { description = '', isForSale = true } = {}) {
  return { id, productId: id + 1, name, displayName: name, displayDescription: description, isForSale, price, created: daysAgo(10) };
}

function product(id, name, price, { isForSale = true } = {}) {
  return { ProductId: id, DeveloperProductId: id + 1, Name: name, displayName: name, Description: '', PriceInRobux: price, IsForSale: isForSale };
}

function jsonResponse(body, status = 200) {
  return { ok: status >= 200 && status < 300, status, json: async () => body };
}

/** A fetch that answers from a routing function `(url) => body | {status, body}`. */
function fakeFetch(route) {
  const calls = [];
  const fn = async (url) => {
    calls.push(url);
    const r = await route(new URL(url));
    if (r && r.__status) return jsonResponse(r.body || {}, r.__status);
    return jsonResponse(r);
  };
  fn.calls = calls;
  return fn;
}

/** A client stub for runScan, with no network at all. */
function stubClient({ charts, details = {}, passes = {}, products = {}, failSorts = [], failPasses = [] }) {
  return {
    async getSort(sortId) {
      if (failSorts.includes(sortId)) throw new Error(`${sortId} down`);
      return { sortId, displayName: sortId === 'top-earning' ? 'Top Earning' : sortId, definition: 'Experiences sorted by total robux spent in the last 7 days.', appliedFilters: 'device=all,age=all,country=all', games: (charts[sortId] || []).map((g, i) => ({ ...g, rank: i + 1 })) };
    },
    async getGameDetails(ids) {
      return new Map(ids.filter((id) => details[id]).map((id) => [id, details[id]]));
    },
    async getGamePasses(id) {
      if (failPasses.includes(id)) throw new Error('HTTP 500');
      return passes[id] || [];
    },
    async getDeveloperProducts(id) {
      return products[id] || [];
    },
  };
}

module.exports = { NOW, daysAgo, chartGame, gameDetails, pass, product, jsonResponse, fakeFetch, stubClient };
