'use strict';

// Static check for Roblox API calls a game script is not allowed to make.
//
// Why this exists: Open Cloud Luau execution (our smoke test) runs with the
// PluginOrOpenCloud capability, and that permission sticks to any code it
// requires, even inside a Sandboxed folder (tried, 2026-12-17). So a
// write like `workspace.FallenPartsDestroyHeight = -120` passes every engine
// test we can run and then throws on every real server. Comet Catchers v10–12
// shipped exactly that: no world, no remotes, players falling forever.
//
// Roblox's own API dump records the security level of every member. From it we
// keep only what is restricted on EVERY class that declares that name (so
// `Size`, `Text` and `Name`, which are game-writable on the common classes,
// never false-positive), plus classes that cannot be created with Instance.new.
// The derived list is committed (roblox/data/api-restrictions.json) so tests
// stay offline and deterministic; refresh it with
// `npm run roblox:api-restrictions`.

const fs = require('fs');
const path = require('path');

const DATA_FILE = path.join(__dirname, '..', 'data', 'api-restrictions.json');

// Methods of Roblox datatypes (RBXScriptConnection/Signal), not of classes.
// Some plugin-only class also declares a member with these names.
const DATATYPE_METHODS = new Set(['Connect', 'ConnectParallel', 'Once', 'Wait', 'Disconnect']);

function writeSecurity(member) {
  const s = member.Security;
  return typeof s === 'string' ? s : s && s.Write;
}

function callSecurity(member) {
  const s = member.Security;
  return typeof s === 'string' ? s : s && s.Read;
}

function buildRestrictions(dump) {
  const propertyLevels = new Map();
  const methodLevels = new Map();
  const notCreatable = [];
  for (const cls of dump.Classes) {
    const tags = new Set(cls.Tags || []);
    if (tags.has('NotCreatable') || tags.has('Service')) notCreatable.push(cls.Name);
    for (const m of cls.Members) {
      if (m.MemberType === 'Property') {
        if (!propertyLevels.has(m.Name)) propertyLevels.set(m.Name, new Set());
        propertyLevels.get(m.Name).add(writeSecurity(m) || 'None');
      } else if (m.MemberType === 'Function' || m.MemberType === 'YieldFunction') {
        if (!methodLevels.has(m.Name)) methodLevels.set(m.Name, new Set());
        methodLevels.get(m.Name).add(callSecurity(m) || 'None');
      }
    }
  }
  const restricted = (levels) =>
    Object.fromEntries(
      [...levels]
        .filter(([, set]) => !set.has('None'))
        .map(([name, set]) => [name, [...set].sort().join('|')])
        .sort(([a], [b]) => a.localeCompare(b)),
    );
  const methods = restricted(methodLevels);
  for (const name of DATATYPE_METHODS) delete methods[name];
  return {
    source: `Roblox API dump ${dump.Version === undefined ? '' : `v${dump.Version} `}`.trim(),
    properties: restricted(propertyLevels),
    methods,
    notCreatable: notCreatable.sort(),
  };
}

function loadRestrictions(file = DATA_FILE) {
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

// Returns [{ line, kind, name, level, text }] for one Luau source.
function scanLuau(source, restrictions) {
  const findings = [];
  const lines = source.split('\n');
  lines.forEach((raw, i) => {
    // Drop comments and string contents so prose and labels never match.
    const code = raw.replace(/--.*$/, '').replace(/"(?:[^"\\]|\\.)*"/g, (s) => (s.startsWith('"') && /^"\w+"$/.test(s) ? s : '""'));
    for (const m of code.matchAll(/[.](\w+)\s*=(?!=)/g)) {
      const level = restrictions.properties[m[1]];
      if (level) findings.push({ line: i + 1, kind: 'property write', name: m[1], level, text: raw.trim() });
    }
    for (const m of code.matchAll(/[:](\w+)\s*\(/g)) {
      const level = restrictions.methods[m[1]];
      if (level) findings.push({ line: i + 1, kind: 'method call', name: m[1], level, text: raw.trim() });
    }
    for (const m of code.matchAll(/Instance\.new\(\s*"(\w+)"/g)) {
      if (restrictions.notCreatable.includes(m[1])) {
        findings.push({ line: i + 1, kind: 'Instance.new', name: m[1], level: 'NotCreatable', text: raw.trim() });
      }
    }
  });
  return findings;
}

function luauFiles(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...luauFiles(full));
    else if (entry.name.endsWith('.luau')) out.push(full);
  }
  return out;
}

function scanGame(gameDir, restrictions = loadRestrictions()) {
  const findings = [];
  for (const file of luauFiles(path.join(gameDir, 'src'))) {
    for (const f of scanLuau(fs.readFileSync(file, 'utf8'), restrictions)) {
      findings.push({ file: path.relative(gameDir, file), ...f });
    }
  }
  return findings;
}

async function fetchDump(fetchImpl = fetch) {
  const version = (await (await fetchImpl('https://setup.rbxcdn.com/versionQTStudio')).text()).trim();
  if (!/^version-[0-9a-f]+$/.test(version)) throw new Error(`unexpected Studio version: ${version}`);
  const res = await fetchImpl(`https://setup.rbxcdn.com/${version}-API-Dump.json`);
  if (!res.ok) throw new Error(`API dump download failed: HTTP ${res.status}`);
  return { version, dump: await res.json() };
}

async function main(argv = process.argv.slice(2)) {
  if (argv[0] === 'refresh') {
    const { version, dump } = await fetchDump();
    const restrictions = { ...buildRestrictions(dump), source: `Roblox API dump for Studio ${version}` };
    fs.mkdirSync(path.dirname(DATA_FILE), { recursive: true });
    fs.writeFileSync(DATA_FILE, `${JSON.stringify(restrictions, null, 1)}\n`);
    console.log(
      `Wrote ${path.relative(process.cwd(), DATA_FILE)}: ${Object.keys(restrictions.properties).length} properties, ` +
        `${Object.keys(restrictions.methods).length} methods, ${restrictions.notCreatable.length} non-creatable classes.`,
    );
    return 0;
  }
  const game = argv[0] || 'comet-catchers';
  const findings = scanGame(path.join(__dirname, '..', 'games', game));
  for (const f of findings) console.log(`${f.file}:${f.line}  ${f.kind} ${f.name} (${f.level})  ${f.text}`);
  console.log(findings.length ? `${findings.length} restricted API use(s).` : 'No restricted API use found.');
  return findings.length ? 1 : 0;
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

module.exports = { buildRestrictions, loadRestrictions, scanLuau, scanGame, DATA_FILE };
