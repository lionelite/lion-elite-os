'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createClient } = require('../src/roblox-client');
const { fakeFetch, chartGame, pass, product } = require('./helpers');

const fast = { minIntervalMs: 0, backoffMs: 1 };

test('getSort follows nextPageToken and ranks continuously across pages', async () => {
  const fetchImpl = fakeFetch((url) => {
    const token = url.searchParams.get('pageToken');
    if (!token) {
      return { sortId: 'top-earning', sortDisplayName: 'Top Earning', topicLayoutData: { infoText: 'by Robux' }, appliedFilters: 'device=all', nextPageToken: 'p2', games: [chartGame(1, 'A'), chartGame(2, 'B')] };
    }
    return { sortId: 'top-earning', games: [chartGame(3, 'C')] };
  });
  const sort = await createClient({ fetchImpl, ...fast }).getSort('top-earning', { pages: 3 });
  assert.equal(sort.displayName, 'Top Earning');
  assert.equal(sort.definition, 'by Robux');
  assert.deepEqual(sort.games.map((g) => [g.rank, g.name]), [[1, 'A'], [2, 'B'], [3, 'C']]);
  assert.equal(fetchImpl.calls.length, 2, 'stops when no further page token');
  assert.match(fetchImpl.calls[0], /sessionId=/, 'explore API requires a session id');
  assert.match(fetchImpl.calls[0], /device=all/);
});

test('getSort stops at the requested page count', async () => {
  const fetchImpl = fakeFetch(() => ({ nextPageToken: 'more', games: [chartGame(1, 'A')] }));
  const sort = await createClient({ fetchImpl, ...fast }).getSort('top-earning', { pages: 2 });
  assert.equal(sort.games.length, 2);
  assert.equal(fetchImpl.calls.length, 2);
});

test('retries 429 and 5xx, then succeeds', async () => {
  let n = 0;
  const fetchImpl = fakeFetch(() => {
    n += 1;
    if (n === 1) return { __status: 429 };
    if (n === 2) return { __status: 503 };
    return { data: [{ id: 7, upVotes: 1, downVotes: 0 }] };
  });
  const body = await createClient({ fetchImpl, ...fast }).getJson('https://games.roblox.com/v1/games/votes?universeIds=7');
  assert.equal(body.data[0].id, 7);
  assert.equal(n, 3);
});

test('does not retry a 4xx answer, and gives up after the retry budget', async () => {
  const notFound = fakeFetch(() => ({ __status: 404 }));
  await assert.rejects(createClient({ fetchImpl: notFound, ...fast }).getJson('https://x.test/a'), /HTTP 404/);
  assert.equal(notFound.calls.length, 1);

  const down = fakeFetch(() => ({ __status: 500 }));
  await assert.rejects(createClient({ fetchImpl: down, ...fast, retries: 2 }).getJson('https://x.test/b'), /HTTP 500/);
  assert.equal(down.calls.length, 3);
});

test('getGameDetails batches universe ids 50 at a time', async () => {
  const ids = Array.from({ length: 120 }, (_, i) => i + 1);
  const fetchImpl = fakeFetch((url) => ({ data: url.searchParams.get('universeIds').split(',').map((id) => ({ id: Number(id), name: `G${id}` })) }));
  const details = await createClient({ fetchImpl, ...fast }).getGameDetails(ids);
  assert.equal(details.size, 120);
  assert.equal(fetchImpl.calls.length, 3);
  assert.equal(details.get(77).name, 'G77');
});

test('getGamePasses and getDeveloperProducts normalize and paginate', async () => {
  const fetchImpl = fakeFetch((url) => {
    if (url.pathname.includes('game-passes')) {
      return url.searchParams.get('pageToken')
        ? { gamePasses: [pass(3, 'Speed', 99)] }
        : { gamePasses: [pass(1, 'VIP', 299), pass(2, 'Old', 50, { isForSale: false })], nextPageToken: 't' };
    }
    return url.searchParams.get('cursor')
      ? { developerProducts: [product(20, '1000 Coins', 199)] }
      : { developerProducts: [product(10, '100 Coins', 25)], nextPageCursor: 'c' };
  });
  const client = createClient({ fetchImpl, ...fast });
  const passes = await client.getGamePasses(42);
  assert.deepEqual(passes.map((p) => [p.name, p.price, p.isForSale]), [['VIP', 299, true], ['Old', 50, false], ['Speed', 99, true]]);
  const products = await client.getDeveloperProducts(42);
  assert.deepEqual(products.map((p) => [p.name, p.price]), [['100 Coins', 25], ['1000 Coins', 199]]);
});

test('the client is read-only: every request is a plain GET with no credentials', async () => {
  const seen = [];
  const fetchImpl = async (url, init) => {
    seen.push(init);
    return { ok: true, status: 200, json: async () => ({ games: [] }) };
  };
  await createClient({ fetchImpl, ...fast }).getSort('top-earning');
  for (const init of seen) {
    assert.equal(init.method, undefined, 'defaults to GET');
    assert.equal(init.body, undefined);
    assert.deepEqual(Object.keys(init.headers), ['accept']);
  }
});
