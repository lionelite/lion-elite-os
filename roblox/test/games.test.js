'use strict';

// Every game under roblox/games/ must carry a blueprint whose identity is
// filled in and whose assets all have provenance. The live comparison against
// today's top earners runs in .github/workflows/roblox-game.yml (it needs the
// network); this test keeps the offline half in the required CI check.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { checkOriginality } = require('../src/originality');

const GAMES = path.join(__dirname, '..', 'games');

const games = fs.existsSync(GAMES)
  ? fs.readdirSync(GAMES).filter((d) => fs.statSync(path.join(GAMES, d)).isDirectory())
  : [];

test('there is at least one game', () => {
  assert.ok(games.length > 0);
});

for (const game of games) {
  const dir = path.join(GAMES, game);

  test(`${game}: blueprint identity and asset provenance pass the gate`, () => {
    const blueprint = JSON.parse(fs.readFileSync(path.join(dir, 'blueprint.json'), 'utf8'));
    const result = checkOriginality(blueprint, []);
    assert.equal(result.ok, true, JSON.stringify(result.blocks));
    assert.ok(blueprint.assets.length > 0, 'assets must be declared, not omitted');
  });

  test(`${game}: has a Rojo project, a server, a client and Lune tests`, () => {
    const project = JSON.parse(fs.readFileSync(path.join(dir, 'default.project.json'), 'utf8'));
    assert.ok(project.tree.ServerScriptService, 'server scripts mapped');
    assert.ok(project.tree.ReplicatedStorage, 'shared modules mapped');
    assert.ok(fs.existsSync(path.join(dir, 'src', 'server', 'init.server.luau')));
    assert.ok(fs.existsSync(path.join(dir, 'src', 'client', 'init.client.luau')));
    assert.ok(fs.existsSync(path.join(dir, 'tests', 'run.luau')));
  });

  test(`${game}: never prompts a purchase without the policy and live-id checks`, () => {
    const src = fs.readFileSync(path.join(dir, 'src', 'server', 'PurchaseService.luau'), 'utf8');
    assert.match(src, /ArePaidRandomItemsRestricted/, 'paid random items policy is consulted');
    assert.match(src, /return true -- not looked up yet: fail closed/, 'unknown policy fails closed');
    assert.match(src, /id == 0 then\s+return false, "NOT_LIVE"/, 'products not created on Roblox are never prompted');
    assert.match(src, /Receipts\.process\(/, 'receipts go through the idempotent processor');
  });

  test(`${game}: game scripts never write capability-protected Workspace properties`, () => {
    // Writing these from a game script throws "lacking capability PluginOrOpenCloud";
    // Open Cloud smoke tests run WITH that capability, so only this check catches it.
    const protectedProps = ['FallenPartsDestroyHeight', 'StreamingEnabled', 'SignalBehavior', 'StreamingMinRadius', 'StreamingTargetRadius'];
    for (const side of ['server', 'client']) {
      const sideDir = path.join(dir, 'src', side);
      for (const file of fs.readdirSync(sideDir).filter((f) => f.endsWith('.luau'))) {
        const src = fs.readFileSync(path.join(sideDir, file), 'utf8');
        for (const prop of protectedProps) {
          assert.doesNotMatch(src, new RegExp(`\\.${prop}\\s*=[^=]`), `${side}/${file} writes ${prop}; set it in default.project.json`);
        }
      }
    }
  });

  test(`${game}: saves only through UpdateAsync with the session lock`, () => {
    const src = fs.readFileSync(path.join(dir, 'src', 'server', 'DataService.luau'), 'utf8');
    assert.doesNotMatch(src, /:SetAsync\(/, 'SetAsync would bypass the lock');
    assert.match(src, /SessionLock\.claim/);
    assert.match(src, /SessionLock\.save/);
  });

  test(`${game}: prices shown to players are read live, and ads are opt-in`, () => {
    const client = fs.readFileSync(path.join(dir, 'src', 'client', 'init.client.luau'), 'utf8');
    // Managed (regional) pricing and Roblox price tests only reach prices read through MarketplaceService.
    assert.match(client, /GetProductInfo/);
    assert.doesNotMatch(client, /"R\$" \.\. Config\.PRODUCTS\[[^\]]+\]\.price/, 'no hard-coded store price in the UI');
    assert.match(client, /GetAdAvailabilityNowAsync/);
    const server = fs.readFileSync(path.join(dir, 'src', 'server', 'GameService.luau'), 'utf8');
    assert.match(server, /ShowRewardedVideoAdAsync/);
    const purchase = fs.readFileSync(path.join(dir, 'src', 'server', 'PurchaseService.luau'), 'utf8');
    assert.match(purchase, /if not profile then\s+-- Still loading[^\n]*\n\s+return Enum\.ProductPurchaseDecision\.NotProcessedYet/, 'a receipt for a loading player is retried, not crashed on');
  });
}
