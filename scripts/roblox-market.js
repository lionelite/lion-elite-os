#!/usr/bin/env node
'use strict';

// Roblox market intelligence CLI.
//
//   node scripts/roblox-market.js scan [--top 100] [--pages 3] [--device all] [--country all] [--blueprints 3]
//   node scripts/roblox-market.js report [--snapshot <file>]
//   node scripts/roblox-market.js blueprint --genre "Simulation" [--snapshot <file>]
//   node scripts/roblox-market.js check <blueprint.json> [--snapshot <file>]
//
// Read-only against Roblox: public GETs only, no login, no API key, no writes.
// Output goes to roblox/output/ (gitignored); the scheduled workflow commits it
// to the automation/roblox-market branch.

const fs = require('node:fs');
const path = require('node:path');

const { createClient } = require('../roblox/src/roblox-client');
const { runScan } = require('../roblox/src/scan');
const { buildBlueprint } = require('../roblox/src/blueprint');
const { checkOriginality } = require('../roblox/src/originality');
const { renderReport } = require('../roblox/src/report');

const OUT = process.env.ROBLOX_OUTPUT_DIR || path.join(__dirname, '..', 'roblox', 'output');

function parseArgs(argv) {
  const args = { _: [] };
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const [k, v] = a.slice(2).split('=');
      args[k] = v !== undefined ? v : argv[i + 1] && !argv[i + 1].startsWith('--') ? argv[++i] : true;
    } else args._.push(a);
  }
  return args;
}

const slug = (s) => String(s).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

function writeFile(file, body) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.tmp`;
  fs.writeFileSync(tmp, body);
  fs.renameSync(tmp, file);
  return file;
}

function latestSnapshot() {
  const dir = path.join(OUT, 'snapshots');
  const files = fs.existsSync(dir) ? fs.readdirSync(dir).filter((f) => f.endsWith('.json')).sort() : [];
  if (!files.length) throw new Error(`No snapshot in ${dir}. Run: npm run roblox:scan`);
  return path.join(dir, files[files.length - 1]);
}

function loadSnapshot(args) {
  const file = args.snapshot ? path.resolve(args.snapshot) : latestSnapshot();
  return { file, snapshot: JSON.parse(fs.readFileSync(file, 'utf8')) };
}

function writeOutputs(snapshot, { blueprintCount }) {
  const date = snapshot.generatedAt.slice(0, 10);
  const blueprints = snapshot.genres.slice(0, blueprintCount).map((g) => buildBlueprint(g));
  const files = [writeFile(path.join(OUT, 'snapshots', `${date}.json`), `${JSON.stringify(snapshot, null, 1)}\n`)];
  for (const b of blueprints) files.push(writeFile(path.join(OUT, 'blueprints', date, `${slug(b.genre)}.json`), `${JSON.stringify(b, null, 2)}\n`));
  const report = renderReport(snapshot, { blueprints });
  files.push(writeFile(path.join(OUT, 'reports', `${date}.md`), report));
  files.push(writeFile(path.join(OUT, 'reports', 'latest.md'), report));
  return files;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const cmd = args._[0] || 'scan';

  if (cmd === 'scan') {
    const client = createClient({ device: args.device || 'all', country: args.country || 'all' });
    const snapshot = await runScan(client, {
      top: Number(args.top || 100),
      pages: Number(args.pages || 3),
      log: (m) => console.error(`[roblox] ${m}`),
    });
    const files = writeOutputs(snapshot, { blueprintCount: Number(args.blueprints || 3) });
    console.log(`Scanned ${snapshot.teardowns.length} top earners. Top genre: ${snapshot.genres[0].genre} (${snapshot.genres[0].opportunity.score}/100).`);
    for (const f of files) console.log(`  wrote ${path.relative(process.cwd(), f)}`);
    // A scan where most store lookups failed is not a usable market read.
    if (snapshot.errors.length > snapshot.teardowns.length / 2) {
      console.error(`[roblox] ${snapshot.errors.length} store lookups failed — treat this scan as incomplete.`);
      process.exitCode = 2;
    }
    return;
  }

  if (cmd === 'report') {
    const { snapshot } = loadSnapshot(args);
    const files = writeOutputs(snapshot, { blueprintCount: Number(args.blueprints || 3) });
    for (const f of files) console.log(`wrote ${path.relative(process.cwd(), f)}`);
    return;
  }

  if (cmd === 'blueprint') {
    const { snapshot } = loadSnapshot(args);
    if (!args.genre) throw new Error(`--genre is required. Genres in this snapshot: ${snapshot.genres.map((g) => g.genre).join(', ')}`);
    const genre = snapshot.genres.find((g) => g.genre.toLowerCase() === String(args.genre).toLowerCase());
    if (!genre) throw new Error(`Genre "${args.genre}" not on the chart. Available: ${snapshot.genres.map((g) => g.genre).join(', ')}`);
    console.log(JSON.stringify(buildBlueprint(genre), null, 2));
    return;
  }

  if (cmd === 'check') {
    const file = args._[1];
    if (!file) throw new Error('Usage: roblox-market.js check <blueprint.json> [--snapshot <file>]');
    const blueprint = JSON.parse(fs.readFileSync(file, 'utf8'));
    const { snapshot, file: snapFile } = loadSnapshot(args);
    const result = checkOriginality(blueprint, snapshot.teardowns);
    console.log(`Originality check against ${snapshot.teardowns.length} games (${path.basename(snapFile)}): ${result.ok ? 'PASS' : 'BLOCKED'}`);
    for (const b of result.blocks) console.log(`  BLOCK ${b.code}: ${b.message}`);
    for (const w of result.warnings) console.log(`  WARN  ${w.code}: ${w.message}`);
    process.exitCode = result.ok ? 0 : 1;
    return;
  }

  throw new Error(`Unknown command "${cmd}". Use scan | report | blueprint | check.`);
}

main().catch((err) => {
  console.error(`[roblox] ${err.message}`);
  process.exitCode = 1;
});
