'use strict';

// Reads the JSON that roblox/video-teardown/PROMPT.md asks ChatGPT (or any
// model that can watch video) to produce, and decides whether the concept in
// it may become a build.
//
// Two kinds of check, both fail closed:
//   1. Is the teardown checkable? Every observation must carry a timestamp,
//      the same discipline lib/video-learning applies: a claim about a video
//      nobody can find in the video is not something to build on.
//   2. Is the concept ours? It runs through the same originality gate as
//      every blueprint, compared against the game in the video (which may not
//      be on the Top Earning chart yet, so the market scan alone would miss
//      it) plus every game in the latest market scan.

const { checkOriginality, normalizeName, tokens } = require('./originality');

const TIMESTAMP = /^\d{1,2}:\d{2}(:\d{2})?$/;

const TEARDOWN_LISTS = {
  coreLoop: 'step',
  firstMinute: 'event',
  progression: 'system',
  retentionHooks: 'hook',
  monetization: 'item',
  socialFeatures: 'feature',
  viralMoments: 'moment',
};

const STORE_TYPES = new Set(['pass', 'product']);
const RANDOM_KINDS = /random|egg|crate|capsule|spin|gacha|loot|roll|chest|case/i;

function str(v) {
  return typeof v === 'string' ? v.trim() : '';
}

/** Pull a JSON object out of a model reply (bare JSON, or the first ```json block). */
function parseReply(text) {
  const raw = String(text || '').trim();
  const fenced = raw.match(/```(?:json)?\s*([\s\S]*?)```/i);
  const body = fenced ? fenced[1] : raw;
  try {
    return JSON.parse(body);
  } catch (e) {
    throw new Error(`The reply is not valid JSON (${e.message}). Ask ChatGPT to answer with only the JSON block.`);
  }
}

function validateTeardown(doc) {
  const problems = [];
  const t = doc.teardown || {};
  if (doc.schemaVersion !== 1) problems.push('schemaVersion must be 1');
  if (!str(doc.source?.gameName)) problems.push('source.gameName is empty');
  if (!str(t.genre)) problems.push('teardown.genre is empty');

  let observations = 0;
  for (const [list, field] of Object.entries(TEARDOWN_LISTS)) {
    const items = t[list];
    if (items !== undefined && !Array.isArray(items)) {
      problems.push(`teardown.${list} must be a list`);
      continue;
    }
    (items || []).forEach((item, i) => {
      if (!str(item?.[field])) problems.push(`teardown.${list}[${i}] has no ${field}`);
      if (!TIMESTAMP.test(str(item?.timestamp))) problems.push(`teardown.${list}[${i}] has no mm:ss timestamp`);
      observations += 1;
    });
  }
  if (!(t.coreLoop || []).length) problems.push('teardown.coreLoop is empty: the core loop is the one thing a teardown must show');
  if (!Array.isArray(t.namedContent)) problems.push('teardown.namedContent must be a list (empty if none were seen)');
  return { problems, observations };
}

function validateConcept(doc) {
  const problems = [];
  const c = doc.concept || {};
  if (!str(c.twist)) problems.push('concept.twist is empty: an original needs a reason to pick it over the source');
  if (!Array.isArray(c.coreLoop) || !c.coreLoop.length) problems.push('concept.coreLoop is empty');
  (c.mechanicsKept || []).forEach((m, i) => {
    if (!TIMESTAMP.test(str(m?.fromTimestamp))) problems.push(`concept.mechanicsKept[${i}] does not cite a timestamp in the video`);
  });
  const seen = new Set();
  (c.store || []).forEach((item, i) => {
    const where = `concept.store[${i}] "${str(item?.name)}"`;
    if (!str(item?.name)) problems.push(`concept.store[${i}] has no name`);
    if (!STORE_TYPES.has(item?.type)) problems.push(`${where} type must be pass or product`);
    if (!Number.isInteger(item?.priceRobux) || item.priceRobux < 1) problems.push(`${where} needs a whole-number Robux price`);
    if (seen.has(normalizeName(item?.name))) problems.push(`${where} duplicates another store listing name`);
    seen.add(normalizeName(item?.name));
    const random = RANDOM_KINDS.test(`${str(item?.kind)} ${str(item?.name)}`);
    if (random && !/odds/i.test(str(item?.description))) {
      problems.push(`${where} is a paid random item, and its description must say the odds are shown before purchase`);
    }
  });
  return problems;
}

/** The game in the video, shaped like a market teardown so the originality gate can compare against it. */
function sourceAsTeardown(doc) {
  const names = (doc.teardown?.namedContent || []).map(str).filter(Boolean);
  const sold = (doc.teardown?.monetization || []).map((m) => str(m?.item)).filter(Boolean);
  return {
    name: str(doc.source?.gameName),
    description: null,
    monetization: { passList: [...names, ...sold].map((name) => ({ name })), productSample: [] },
  };
}

/** Their names showing up anywhere in our copy, not only as an exact item name. */
function leakedNames(doc) {
  const c = doc.concept || {};
  const ours = normalizeName([
    c.identity?.name, c.identity?.theme, c.identity?.description, c.twist,
    ...(c.namedContent || []).map((n) => n?.name),
    ...(c.store || []).flatMap((s) => [s?.name, s?.description]),
  ].map(str).join(' | '));
  const theirs = [str(doc.source?.gameName), ...(doc.teardown?.namedContent || []).map(str)];
  const leaks = [];
  for (const name of theirs) {
    const n = normalizeName(name);
    // Only names that carry a distinctive word: "Coins" or "VIP" are conventions.
    if (!n || !tokens(n).some((t) => t.length >= 4)) continue;
    if (` ${ours} `.includes(` ${n} `)) leaks.push(name);
  }
  return leaks;
}

/**
 * @param {object} doc         parsed ChatGPT reply
 * @param {Array}  marketTeardowns  teardowns from the latest market scan ([] if none)
 */
function reviewVideoConcept(doc, marketTeardowns = []) {
  const teardown = validateTeardown(doc);
  const conceptProblems = validateConcept(doc);
  const c = doc.concept || {};
  const blueprint = {
    identity: c.identity || null,
    namedContent: (c.namedContent || []).map((n) => ({ name: str(n?.name), kind: str(n?.kind) })),
    assets: c.assets || [],
  };
  const source = sourceAsTeardown(doc);
  const originality = checkOriginality(blueprint, [source, ...marketTeardowns]);
  const leaks = leakedNames(doc);
  for (const name of leaks) {
    originality.blocks.push({ code: 'SOURCE_NAME_IN_COPY', item: name, message: `"${name}" from the video appears in our name, description or store copy.` });
  }
  if (!(c.assets || []).length) {
    originality.blocks.push({ code: 'ASSET_PROVENANCE', message: 'concept.assets is empty: declare every asset and its source.' });
  }
  const ok = !teardown.problems.length && !conceptProblems.length && !originality.blocks.length;
  return {
    ok,
    source: source.name,
    concept: str(c.identity?.name) || null,
    observations: teardown.observations,
    comparedAgainst: 1 + marketTeardowns.length,
    teardownProblems: teardown.problems,
    conceptProblems,
    blocks: originality.blocks,
    warnings: originality.warnings,
  };
}

module.exports = { parseReply, reviewVideoConcept, validateTeardown, validateConcept, leakedNames, TIMESTAMP };
