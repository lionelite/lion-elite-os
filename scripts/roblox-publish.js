#!/usr/bin/env node
'use strict';

// Publishes a Roblox game from roblox/games/<game> through Open Cloud.
//
//   plan        show the store the game expects, and (with a key) what is live
//   sync-store  create missing passes/products (needs --yes), write StoreIds.luau
//   ids         write StoreIds.luau from the live store without creating anything
//   upload      upload a built place: --file X.rbxlx, saved only unless --publish
//   smoke       run tools/cloud-smoke.luau in a real Roblox server: --version N
//
// Env: ROBLOX_OPEN_CLOUD_API_KEY (secret), ROBLOX_UNIVERSE_ID, ROBLOX_PLACE_ID.
// Nothing here runs on a schedule: .github/workflows/roblox-publish.yml is
// manual dispatch only, and publishing is the owner's call.

const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { createOpenCloud } = require('../roblox/src/publish/open-cloud');
const { planStore, missingIds } = require('../roblox/src/publish/store-sync');
const { renderStoreIds } = require('../roblox/src/publish/store-ids');
const { scanGame } = require('../roblox/src/api-security');

const GAMES_DIR = path.join(__dirname, '..', 'roblox', 'games');

function parseArgs(argv) {
  const args = { _: [] };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (!a.startsWith('--')) {
      args._.push(a);
      continue;
    }
    const key = a.slice(2);
    const next = argv[i + 1];
    if (next === undefined || next.startsWith('--')) args[key] = true;
    else {
      args[key] = next;
      i += 1;
    }
  }
  return args;
}

function gameDir(game, gamesDir = GAMES_DIR) {
  if (!/^[a-z0-9-]+$/.test(game || '')) throw new Error('--game must be a folder name under roblox/games');
  const dir = path.join(gamesDir, game);
  if (!fs.existsSync(path.join(dir, 'default.project.json'))) throw new Error(`no Roblox game at ${dir}`);
  return dir;
}

function desiredStore(dir, args) {
  if (args['store-json']) return JSON.parse(fs.readFileSync(args['store-json'], 'utf8'));
  const out = execFileSync('lune', ['run', 'tools/export-store'], { cwd: dir, encoding: 'utf8' });
  return JSON.parse(out);
}

function requireId(name, value) {
  const n = Number(value);
  if (!Number.isSafeInteger(n) || n <= 0) throw new Error(`${name} must be set to a numeric id`);
  return n;
}

async function liveStore(cloud, universeId) {
  const passes = await cloud.listGamePasses(universeId);
  const products = await cloud.listDeveloperProducts(universeId);
  return { passes, products };
}

function describeStep(s) {
  if (s.action === 'create') return `create at R$${s.price}`;
  if (s.action === 'drift') {
    const parts = s.drift.map((d) => `${d.field}: live ${JSON.stringify(d.have)} vs config ${JSON.stringify(d.want)}`);
    return `live id ${s.id}, DRIFT ${parts.join('; ')}`;
  }
  return `live id ${s.id}`;
}

function printPlan(plan, log) {
  for (const s of plan.steps) {
    log(`  ${s.action.padEnd(6)} ${s.kind.padEnd(7)} ${s.key.padEnd(18)} "${s.name}"  ${describeStep(s)}`);
  }
  for (const u of plan.unmanaged) log(`  note   ${u.kind} "${u.name}" (${u.id}) is live but not in the game config`);
  for (const d of plan.duplicates) log(`  BLOCK  two live items share a name: ${d}`);
}

function storeIdsPath(dir) {
  return path.join(dir, 'src', 'shared', 'StoreIds.luau');
}

// Keys whose id is a positive number in the generated StoreIds.luau.
function liveKeysIn(storeIdsSource) {
  const keys = new Set();
  for (const m of storeIdsSource.matchAll(/^\s*([A-Za-z_][A-Za-z0-9_]*) = ([1-9][0-9]*),$/gm)) keys.add(m[1]);
  return keys;
}

async function main(argv = process.argv.slice(2), env = process.env, deps = {}) {
  const log = deps.log || console.log;
  const err = deps.error || console.error;
  const args = parseArgs(argv);
  const command = args._[0];
  const dir = gameDir(args.game || 'comet-catchers', deps.gamesDir);
  const makeCloud = deps.createOpenCloud || createOpenCloud;
  const hasKey = Boolean((env.ROBLOX_OPEN_CLOUD_API_KEY || '').trim());

  if (!['plan', 'sync-store', 'ids', 'upload', 'smoke'].includes(command)) {
    err('Usage: roblox-publish.js <plan|sync-store|ids|upload|smoke> [--game comet-catchers] ...');
    return 2;
  }

  if (command === 'plan' && !hasKey) {
    const desired = desiredStore(dir, args);
    log('No ROBLOX_OPEN_CLOUD_API_KEY: showing the store the game expects (nothing live was read).');
    for (const p of desired.passes) log(`  pass     ${p.key.padEnd(18)} R$${p.price}  "${p.name}"`);
    for (const p of desired.products) log(`  product  ${p.key.padEnd(18)} R$${p.price}  "${p.name}"`);
    return 0;
  }

  const cloud = makeCloud({ apiKey: env.ROBLOX_OPEN_CLOUD_API_KEY });
  const universeId = requireId('ROBLOX_UNIVERSE_ID', args.universe || env.ROBLOX_UNIVERSE_ID);

  if (command === 'plan' || command === 'sync-store' || command === 'ids') {
    const desired = desiredStore(dir, args);
    let plan = planStore(desired, await liveStore(cloud, universeId));
    printPlan(plan, log);
    if (plan.blocked) {
      err('Refusing: duplicate live names make the match ambiguous. Rename or archive one on Roblox.');
      return 1;
    }
    if (command === 'plan') return 0;

    const toCreate = plan.steps.filter((s) => s.action === 'create');
    if (command === 'sync-store' && toCreate.length) {
      if (args.yes !== true) {
        err(`${toCreate.length} item(s) would be created. Re-run with --yes to create them.`);
        return 1;
      }
      for (const s of toCreate) {
        const fields = { name: s.name, description: s.description, price: s.price };
        if (s.kind === 'pass') await cloud.createGamePass(universeId, fields);
        else await cloud.createDeveloperProduct(universeId, fields);
        log(`  created ${s.kind} "${s.name}" at R$${s.price}`);
      }
      // Re-read rather than trusting create responses: the ids written are the ones Roblox lists.
      plan = planStore(desired, await liveStore(cloud, universeId));
    }
    fs.writeFileSync(storeIdsPath(dir), renderStoreIds(plan.ids, { universeId }));
    const count = Object.keys(plan.ids.passes).length + Object.keys(plan.ids.products).length;
    log(`Wrote StoreIds.luau with ${count} live ids.`);
    const missing = missingIds(desired, plan.ids);
    if (missing.length) log(`Not live yet (will not be sold): ${missing.join(', ')}`);
    return 0;
  }

  const placeId = requireId('ROBLOX_PLACE_ID', args.place || env.ROBLOX_PLACE_ID);

  if (command === 'upload') {
    if (typeof args.file !== 'string' || !fs.existsSync(args.file)) throw new Error('--file must point at a built place file');
    const publish = args.publish === true;
    // Open Cloud smoke tests cannot see API a game script may not use (they run
    // elevated), so refuse to upload source that uses any.
    const restricted = scanGame(dir);
    if (restricted.length) {
      err(`Refusing to upload: ${restricted.length} use(s) of Roblox API game scripts may not call:\n${restricted.map((f) => `  ${f.file}:${f.line} ${f.kind} ${f.name} (${f.level})`).join('\n')}`);
      return 1;
    }
    if (publish && args['allow-partial-store'] !== true) {
      const desired = desiredStore(dir, args);
      const live = liveKeysIn(fs.readFileSync(storeIdsPath(dir), 'utf8'));
      const absent = [...desired.passes, ...desired.products].filter((p) => !live.has(p.key));
      if (absent.length) {
        err(`Refusing to publish with ${absent.length} store item(s) not live: ${absent.map((p) => p.key).join(', ')}. Run sync-store first, or pass --allow-partial-store.`);
        return 1;
      }
    }
    const result = await cloud.uploadPlace(placeId, fs.readFileSync(args.file), {
      published: publish,
      fileName: path.basename(args.file),
    });
    log(`${publish ? 'Published' : 'Saved (not published)'} place ${placeId} as version ${result.versionNumber}.`);
    if (env.GITHUB_OUTPUT) fs.appendFileSync(env.GITHUB_OUTPUT, `version=${result.versionNumber}\n`);
    return 0;
  }

  // smoke
  const version = requireId('--version', args.version);
  const script = fs.readFileSync(path.join(dir, 'tools', 'cloud-smoke.luau'), 'utf8');
  const run = await cloud.runLuau(universeId, placeId, version, script);
  const report = run.results[0] || {};
  log(JSON.stringify({ state: run.state, error: run.error, ...report }, null, 2));
  return run.state === 'COMPLETE' && report.ok === true ? 0 : 1;
}

if (require.main === module) {
  main().then(
    (code) => {
      process.exitCode = code;
    },
    (e) => {
      console.error(e.message);
      process.exitCode = 1;
    },
  );
}

module.exports = { main, parseArgs, liveKeysIn };
