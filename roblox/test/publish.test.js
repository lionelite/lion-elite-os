'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const { createOpenCloud, OpenCloudError } = require('../src/publish/open-cloud');
const { planStore, missingIds } = require('../src/publish/store-sync');
const { renderStoreIds } = require('../src/publish/store-ids');
const { main, liveKeysIn } = require('../../scripts/roblox-publish');

const KEY = 'test-key-SECRET-123';

const desired = {
  passes: [
    { key: 'vip', name: 'VIP', description: 'VIP perks.', price: 249 },
    { key: 'magnet', name: 'Comet Magnet', description: 'Comets fly to you.', price: 189 },
  ],
  products: [{ key: 'pouch', name: 'Stardust Pouch', description: '10 minutes of income.', price: 69 }],
};

// A minimal in-memory Roblox: the endpoints, payload shapes and async
// operations follow the Open Cloud OpenAPI spec.
function fakeRoblox({ passes = [], products = [], failFirst = 0 } = {}) {
  const state = { passes: [...passes], products: [...products], calls: [], nextId: 1000, uploads: [], fails: failFirst };
  async function fetchImpl(url, init = {}) {
    const u = new URL(url);
    const method = init.method || 'GET';
    state.calls.push({ method, path: u.pathname, headers: init.headers });
    const json = (status, body) => ({ ok: status < 300, status, text: async () => JSON.stringify(body) });
    if (init.headers['x-api-key'] !== KEY) return json(401, { message: 'bad key' });
    if (state.fails > 0) {
      state.fails -= 1;
      return json(503, { message: 'try later' });
    }
    let m;
    if (method === 'GET' && (m = u.pathname.match(/^\/game-passes\/v1\/universes\/(\d+)\/game-passes\/creator$/))) {
      return json(200, { gamePasses: state.passes, nextPageToken: null });
    }
    if (method === 'GET' && u.pathname.match(/^\/developer-products\/v2\/universes\/\d+\/developer-products\/creator$/)) {
      return json(200, { developerProducts: state.products, nextPageToken: null });
    }
    if (method === 'POST' && u.pathname.match(/^\/game-passes\/v1\/universes\/\d+\/game-passes$/)) {
      const f = init.body;
      const item = {
        gamePassId: (state.nextId += 1),
        name: f.get('name'),
        description: f.get('description'),
        isForSale: f.get('isForSale') === 'true',
        priceInformation: { defaultPriceInRobux: Number(f.get('price')) },
      };
      state.passes.push(item);
      return json(200, item);
    }
    if (method === 'POST' && u.pathname.match(/^\/developer-products\/v2\/universes\/\d+\/developer-products$/)) {
      const f = init.body;
      const item = {
        productId: (state.nextId += 1),
        name: f.get('name'),
        description: f.get('description'),
        isForSale: f.get('isForSale') === 'true',
        priceInformation: { defaultPriceInRobux: Number(f.get('price')) },
      };
      state.products.push(item);
      return json(200, item);
    }
    if (method === 'PATCH' && (m = u.pathname.match(/^\/assets\/v1\/assets\/(\d+)$/))) {
      const request = JSON.parse(init.body.get('request'));
      const file = init.body.get('fileContent');
      state.uploads.push({ request, type: file.type, size: file.size });
      return json(200, { path: 'operations/op-1' });
    }
    if (method === 'GET' && u.pathname === '/assets/v1/operations/op-1') {
      const last = state.uploads[state.uploads.length - 1];
      return json(200, { path: 'operations/op-1', done: true, response: { path: 'assets/1', revisionId: '7', isPublished: last.request.published } });
    }
    if (method === 'POST' && u.pathname.endsWith('/luau-execution-session-tasks')) {
      state.luauScript = JSON.parse(init.body).script;
      return json(200, { path: 'universes/1/places/2/versions/7/luau-execution-sessions/s/tasks/t', state: 'QUEUED' });
    }
    if (method === 'GET' && u.pathname === '/cloud/v2/universes/1/places/2/versions/7/luau-execution-sessions/s/tasks/t') {
      return json(200, { state: 'COMPLETE', output: { results: [{ ok: true, problems: [], checks: ['x'] }] } });
    }
    return json(404, { message: `unhandled ${method} ${u.pathname}` });
  }
  return { state, fetchImpl };
}

const fastCloud = (fetchImpl) => (opts) =>
  createOpenCloud({ ...opts, fetchImpl, sleep: async () => {}, pollIntervalMs: 0 });

function tempGame() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'rbx-publish-'));
  const dir = path.join(root, 'demo');
  fs.mkdirSync(path.join(dir, 'src', 'shared'), { recursive: true });
  fs.mkdirSync(path.join(dir, 'tools'), { recursive: true });
  fs.writeFileSync(path.join(dir, 'default.project.json'), '{}');
  fs.writeFileSync(path.join(dir, 'src', 'shared', 'StoreIds.luau'), renderStoreIds({ passes: {}, products: {} }));
  fs.writeFileSync(path.join(dir, 'tools', 'cloud-smoke.luau'), 'return { ok = true }');
  const storeJson = path.join(root, 'store.json');
  fs.writeFileSync(storeJson, JSON.stringify(desired));
  fs.writeFileSync(path.join(root, 'place.rbxlx'), '<roblox></roblox>');
  return { root, dir, storeJson, place: path.join(root, 'place.rbxlx') };
}

function run(argv, { roblox, game, env = {} }) {
  const out = [];
  return main(argv.concat(['--game', 'demo', '--store-json', game.storeJson]), {
    ROBLOX_OPEN_CLOUD_API_KEY: KEY,
    ROBLOX_UNIVERSE_ID: '1',
    ROBLOX_PLACE_ID: '2',
    ...env,
  }, {
    createOpenCloud: fastCloud(roblox.fetchImpl),
    gamesDir: game.root,
    log: (l) => out.push(l),
    error: (l) => out.push(l),
  }).then((code) => ({ code, out: out.join('\n') }));
}

test('planStore matches by name, creates only what is missing, and reports drift without changing it', () => {
  const plan = planStore(desired, {
    passes: [
      { gamePassId: 11, name: 'VIP', description: 'VIP perks.', isForSale: true, priceInformation: { defaultPriceInRobux: 299 } },
      { gamePassId: 12, name: 'Old Pass', description: '', priceInformation: { defaultPriceInRobux: 5 } },
    ],
    products: [],
  });
  const byKey = Object.fromEntries(plan.steps.map((s) => [s.key, s]));
  assert.equal(byKey.vip.action, 'drift');
  assert.deepEqual(byKey.vip.drift, [{ field: 'price', want: 249, have: 299 }]);
  assert.equal(byKey.magnet.action, 'create');
  assert.equal(byKey.pouch.action, 'create');
  assert.deepEqual(plan.ids, { passes: { vip: 11 }, products: {} });
  assert.deepEqual(plan.unmanaged.map((u) => u.name), ['Old Pass']);
  assert.deepEqual(missingIds(desired, plan.ids), ['pass:magnet', 'product:pouch']);
  assert.equal(plan.blocked, false);
});

test('planStore refuses when two live items share a name', () => {
  const plan = planStore(desired, {
    passes: [
      { gamePassId: 1, name: 'VIP', priceInformation: { defaultPriceInRobux: 249 } },
      { gamePassId: 2, name: 'VIP', priceInformation: { defaultPriceInRobux: 249 } },
    ],
  });
  assert.equal(plan.blocked, true);
});

test('renderStoreIds rejects anything that is not an identifier and a positive integer id', () => {
  assert.match(renderStoreIds({ passes: { vip: 5 }, products: {} }, { universeId: 9 }), /vip = 5,/);
  assert.throws(() => renderStoreIds({ passes: { 'vip = 1 } os.exit() --': 5 }, products: {} }), /invalid store key/);
  assert.throws(() => renderStoreIds({ passes: { vip: -1 }, products: {} }), /invalid id/);
  assert.throws(() => renderStoreIds({ passes: { vip: '5; error()' }, products: {} }), /invalid id/);
});

test('the client sends the key only as x-api-key, retries 5xx, and never puts the key in an error', async () => {
  const roblox = fakeRoblox({ failFirst: 2 });
  const cloud = fastCloud(roblox.fetchImpl)({ apiKey: KEY });
  assert.deepEqual(await cloud.listGamePasses(1), []);
  assert.ok(roblox.state.calls.every((c) => c.headers['x-api-key'] === KEY));
  assert.ok(roblox.state.calls.every((c) => !c.path.includes(KEY)));

  const echo = async () => ({ ok: false, status: 400, text: async () => `bad request for key ${KEY}` });
  const leaky = createOpenCloud({ apiKey: KEY, fetchImpl: echo, sleep: async () => {} });
  await assert.rejects(leaky.listGamePasses(1), (e) => {
    assert.ok(e instanceof OpenCloudError);
    assert.ok(!e.message.includes(KEY), 'key must be redacted');
    return true;
  });
  assert.throws(() => createOpenCloud({ apiKey: '' }), /ROBLOX_OPEN_CLOUD_API_KEY/);
});

test('plan without a key reads nothing live', async () => {
  const game = tempGame();
  const roblox = fakeRoblox();
  const r = await run(['plan'], { roblox, game, env: { ROBLOX_OPEN_CLOUD_API_KEY: '' } });
  assert.equal(r.code, 0);
  assert.match(r.out, /nothing live was read/);
  assert.equal(roblox.state.calls.length, 0);
});

test('sync-store creates nothing without --yes', async () => {
  const game = tempGame();
  const roblox = fakeRoblox();
  const r = await run(['sync-store'], { roblox, game });
  assert.equal(r.code, 1);
  assert.match(r.out, /3 item\(s\) would be created/);
  assert.equal(roblox.state.passes.length + roblox.state.products.length, 0);
});

test('sync-store --yes creates the missing items once, writes their ids, and a re-run creates nothing', async () => {
  const game = tempGame();
  const roblox = fakeRoblox({
    passes: [{ gamePassId: 50, name: 'VIP', description: 'VIP perks.', isForSale: true, priceInformation: { defaultPriceInRobux: 249 } }],
  });
  const r = await run(['sync-store', '--yes'], { roblox, game });
  assert.equal(r.code, 0, r.out);
  assert.equal(roblox.state.passes.length, 2);
  assert.equal(roblox.state.products.length, 1);
  const created = roblox.state.passes.find((p) => p.name === 'Comet Magnet');
  assert.equal(created.priceInformation.defaultPriceInRobux, 189);
  assert.equal(created.isForSale, true);

  const ids = fs.readFileSync(path.join(game.dir, 'src', 'shared', 'StoreIds.luau'), 'utf8');
  assert.deepEqual([...liveKeysIn(ids)].sort(), ['magnet', 'pouch', 'vip']);
  assert.match(ids, /vip = 50,/);

  const again = await run(['sync-store', '--yes'], { roblox, game });
  assert.equal(again.code, 0);
  assert.equal(roblox.state.passes.length + roblox.state.products.length, 3, 'idempotent');
});

test('upload saves without publishing by default, and refuses to publish with the store incomplete', async () => {
  const game = tempGame();
  const roblox = fakeRoblox();
  const saved = await run(['upload', '--file', game.place], { roblox, game });
  assert.equal(saved.code, 0, saved.out);
  assert.match(saved.out, /Saved \(not published\).*version 7/);
  assert.equal(roblox.state.uploads[0].request.published, false);
  assert.equal(roblox.state.uploads[0].request.assetType, 'Place');
  assert.equal(roblox.state.uploads[0].type, 'application/xml');

  const refused = await run(['upload', '--file', game.place, '--publish'], { roblox, game });
  assert.equal(refused.code, 1);
  assert.match(refused.out, /Refusing to publish with 3 store item/);
  assert.equal(roblox.state.uploads.length, 1);

  await run(['sync-store', '--yes'], { roblox, game });
  const published = await run(['upload', '--file', game.place, '--publish'], { roblox, game });
  assert.equal(published.code, 0, published.out);
  assert.equal(roblox.state.uploads[1].request.published, true);
});

test('upload refuses source that uses API a game script may not call', async () => {
  const game = tempGame();
  const roblox = fakeRoblox();
  fs.mkdirSync(path.join(game.dir, 'src', 'server'), { recursive: true });
  fs.writeFileSync(path.join(game.dir, 'src', 'server', 'World.luau'), 'workspace.FallenPartsDestroyHeight = -120\n');
  const r = await run(['upload', '--file', game.place], { roblox, game });
  assert.equal(r.code, 1);
  assert.match(r.out, /Refusing to upload: 1 use.*\n.*World\.luau:1 property write FallenPartsDestroyHeight/);
  assert.equal(roblox.state.uploads.length, 0);
});

test('smoke runs the game smoke script in a cloud server and passes only on ok', async () => {
  const game = tempGame();
  const roblox = fakeRoblox();
  const r = await run(['smoke', '--version', '7'], { roblox, game });
  assert.equal(r.code, 0, r.out);
  assert.equal(roblox.state.luauScript, 'return { ok = true }');
});

test('the real game ships an empty StoreIds and the smoke script checks the live store', () => {
  const dir = path.join(__dirname, '..', 'games', 'comet-catchers');
  const ids = fs.readFileSync(path.join(dir, 'src', 'shared', 'StoreIds.luau'), 'utf8');
  assert.equal(liveKeysIn(ids).size, 0, 'live ids must never be committed');
  const purchase = fs.readFileSync(path.join(dir, 'src', 'server', 'PurchaseService.luau'), 'utf8');
  assert.match(purchase, /pass\.id = StoreIds\.passes\[passKey\] or 0/);
  const smoke = fs.readFileSync(path.join(dir, 'tools', 'cloud-smoke.luau'), 'utf8');
  assert.match(smoke, /GetProductInfo/);
  assert.match(smoke, /ok = #problems == 0/);
});
