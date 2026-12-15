#!/usr/bin/env node
'use strict';

// npm run roblox:video -- <reply.json> [--snapshot <file>]
//
// Checks a ChatGPT video teardown + reinvented concept (see
// roblox/video-teardown/PROMPT.md). Exit 0 = the concept may become a build,
// 1 = blocked, with every reason printed. A passing concept is copied to
// roblox/output/video-concepts/ (gitignored) for the build step.

const fs = require('node:fs');
const path = require('node:path');
const { parseReply, reviewVideoConcept } = require('../roblox/src/video-teardown');

const OUT = path.join(__dirname, '..', 'roblox', 'output');

function latestSnapshot(explicit) {
  if (explicit) return path.resolve(explicit);
  const dir = path.join(OUT, 'snapshots');
  if (!fs.existsSync(dir)) return null;
  const files = fs.readdirSync(dir).filter((f) => f.endsWith('.json')).sort();
  return files.length ? path.join(dir, files[files.length - 1]) : null;
}

function run(argv = process.argv.slice(2), log = console.log) {
  const file = argv.find((a) => !a.startsWith('--'));
  const snapIdx = argv.indexOf('--snapshot');
  if (!file) {
    log('Usage: npm run roblox:video -- <chatgpt-reply.json> [--snapshot <file>]');
    return 2;
  }
  const doc = parseReply(fs.readFileSync(file, 'utf8'));
  const snapFile = latestSnapshot(snapIdx >= 0 ? argv[snapIdx + 1] : null);
  const market = snapFile ? JSON.parse(fs.readFileSync(snapFile, 'utf8')).teardowns || [] : [];

  const r = reviewVideoConcept(doc, market);
  log(`Source: "${r.source}"   Concept: "${r.concept ?? '(none)'}"   ${r.observations} timestamped observations`);
  log(snapFile
    ? `Originality compared against the video's game + ${market.length} games from ${path.basename(snapFile)}.`
    : 'No market scan found: compared against the video\'s game only. Run `npm run roblox:scan` for the full check.');
  for (const p of r.teardownProblems) log(`  TEARDOWN ${p}`);
  for (const p of r.conceptProblems) log(`  CONCEPT  ${p}`);
  for (const b of r.blocks) log(`  BLOCK    ${b.code}: ${b.message}`);
  for (const w of r.warnings) log(`  WARN     ${w.code}: ${w.message}`);
  log(r.ok ? 'PASS: this concept can go to a build.' : 'BLOCKED: fix the items above (usually names or copy), then re-run.');

  if (r.ok) {
    const slug = String(r.concept).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 60) || 'concept';
    const dest = path.join(OUT, 'video-concepts', `${new Date().toISOString().slice(0, 10)}-${slug}.json`);
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.writeFileSync(dest, `${JSON.stringify({ review: r, ...doc }, null, 2)}\n`);
    log(`Saved ${path.relative(process.cwd(), dest)}`);
  }
  return r.ok ? 0 : 1;
}

if (require.main === module) {
  try {
    process.exitCode = run();
  } catch (e) {
    console.error(`[roblox:video] ${e.message}`);
    process.exitCode = 1;
  }
}

module.exports = { run };
