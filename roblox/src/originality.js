'use strict';

// The line between "built on what works" and "a copy". Mechanics, genres and
// pricing structures are free to use. Another game's name, description,
// characters/items sold by name, and assets are not, and a game carrying them
// gets DMCA'd or moderated off the platform, taking the group's earnings with
// it. This gate fails closed: a blueprint with no identity, a look-alike name,
// a lifted description, a reused named item, or an asset without provenance
// does not pass.

const { PATTERNS } = require('./teardown');

// Genre words every game in a category shares. Reusing these is fine.
const GENERIC_TERMS = new Set([
  'simulator', 'sim', 'tycoon', 'tower', 'defense', 'defence', 'obby', 'rng', 'anime', 'adventure', 'adventures',
  'battlegrounds', 'battleground', 'legends', 'legend', 'world', 'worlds', 'life', 'city', 'island', 'islands',
  'escape', 'survival', 'survive', 'hunt', 'hunters', 'hunter', 'race', 'racing', 'clicker', 'idle', 'pet', 'pets',
  'fighting', 'fight', 'arena', 'wars', 'war', 'battle', 'royale', 'craft', 'farm', 'farming', 'grow', 'garden',
  'build', 'builder', 'hood', 'school', 'roleplay', 'rp', 'story', 'quest', 'dungeon', 'raid', 'kingdom', 'empire',
  'fishing', 'fish', 'basketball', 'soccer', 'football', 'boxing', 'horror', 'game', 'games', 'super', 'mega',
  'ultimate', 'new', 'best', 'pro', 'online', 'nights', 'night', 'forest', 'steal', 'evade', 'mining', 'mine',
]);

// Words every store uses ("2x Coins", "VIP", "Starter Pack"). An item name made
// only of these, or of words a store-pattern regex already recognises, is a
// convention, not someone's content.
const STORE_WORDS = new Set([
  'coins', 'coin', 'cash', 'gems', 'gem', 'gold', 'money', 'bucks', 'diamonds', 'tokens', 'points', 'pack', 'packs',
  'double', 'triple', 'vip', 'premium', 'starter', 'bundle', 'pass', 'gamepass', 'boost', 'boosts', 'luck', 'lucky',
  'speed', 'extra', 'more', 'slot', 'slots', 'storage', 'auto', 'skip', 'revive', 'gift', 'admin', 'radio', 'trail',
  'aura', 'title', 'sale', 'off', 'huge', 'mega', 'super', 'ultra', 'deluxe', 'exclusive', 'limited', 'permanent',
  'golden', 'shiny', 'rainbow', 'egg', 'eggs', 'crate', 'spin', 'spins', 'roll', 'rolls', 'xp', 'level', 'levels',
]);

const STOPWORDS = new Set(['the', 'a', 'an', 'of', 'and', 'or', 'in', 'on', 'to', 'for', 'with', 'but', 'by', 'at', 'is', 'your', 'you', 'my', 'x']);

/** Strip emoji, update tags and bracketed noise: "[🩷UPD 21.5⛩️] Anime Adventures" → "anime adventures". */
function normalizeName(name) {
  return String(name || '')
    .toLowerCase()
    .replace(/[[(【][^\])】]*[\])】]/g, ' ')
    .replace(/\bupd(ate)?\s*[\d.]+\b/g, ' ')
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function tokens(text) {
  return normalizeName(text).split(' ').filter((t) => t && !STOPWORDS.has(t));
}

function jaccard(a, b) {
  const A = new Set(a);
  const B = new Set(b);
  if (!A.size || !B.size) return 0;
  let inter = 0;
  for (const t of A) if (B.has(t)) inter += 1;
  return inter / (A.size + B.size - inter);
}

function levenshteinRatio(a, b) {
  if (!a.length && !b.length) return 1;
  const prev = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i += 1) {
    let diag = prev[0];
    prev[0] = i;
    for (let j = 1; j <= b.length; j += 1) {
      const tmp = prev[j];
      prev[j] = Math.min(prev[j] + 1, prev[j - 1] + 1, diag + (a[i - 1] === b[j - 1] ? 0 : 1));
      diag = tmp;
    }
  }
  return 1 - prev[b.length] / Math.max(a.length, b.length);
}

function isDistinctiveToken(t) {
  return t.length >= 4 && !/^\d+$/.test(t) && !GENERIC_TERMS.has(t) && !STORE_WORDS.has(t) && !STOPWORDS.has(t)
    && !PATTERNS.some((p) => p.re.test(t));
}

/** True when a normalized item name carries at least one non-conventional word. */
function isDistinctiveName(normalized) {
  return normalized.split(' ').some(isDistinctiveToken);
}

const ALLOWED_ASSET_SOURCES = new Set(['original', 'licensed', 'roblox-creator-store']);

/**
 * @param {object} blueprint   from buildBlueprint(), with identity/namedContent/assets filled in
 * @param {Array}  teardowns   every scanned game (the comparison set)
 * @returns {{ ok: boolean, blocks: object[], warnings: object[] }}
 */
function checkOriginality(blueprint, teardowns, { nameSimilarity = 0.8, tokenOverlap = 0.6, descriptionOverlap = 0.5 } = {}) {
  const blocks = [];
  const warnings = [];
  const id = blueprint.identity || {};

  for (const field of ['name', 'theme', 'description']) {
    if (!id[field] || !String(id[field]).trim()) {
      blocks.push({ code: 'IDENTITY_MISSING', field, message: `identity.${field} must be our own, and it is empty.` });
    }
  }

  if (id.name) {
    const ours = normalizeName(id.name);
    const ourTokens = tokens(id.name);
    const distinctive = new Map(); // term → game names using it
    for (const t of teardowns) {
      const theirs = normalizeName(t.name);
      const ratio = levenshteinRatio(ours, theirs);
      const overlap = jaccard(ourTokens, tokens(t.name));
      if (ratio >= nameSimilarity || overlap >= tokenOverlap) {
        blocks.push({ code: 'NAME_TOO_SIMILAR', against: t.name, similarity: Math.round(Math.max(ratio, overlap) * 100) / 100, message: `"${id.name}" reads as "${t.name}".` });
      }
      for (const term of tokens(t.name)) {
        if (term.length >= 4 && !GENERIC_TERMS.has(term) && !/^\d+$/.test(term)) {
          if (!distinctive.has(term)) distinctive.set(term, []);
          distinctive.get(term).push(t.name);
        }
      }
    }
    for (const term of ourTokens) {
      if (distinctive.has(term)) {
        warnings.push({ code: 'SHARED_DISTINCTIVE_TERM', term, against: distinctive.get(term).slice(0, 3), message: `"${term}" is a distinctive word in a top game's name; a human should confirm it is not their brand.` });
      }
    }
  }

  if (id.description) {
    const ours = tokens(id.description);
    for (const t of teardowns) {
      if (!t.description) continue;
      const overlap = jaccard(ours, tokens(t.description));
      if (overlap >= descriptionOverlap) {
        blocks.push({ code: 'DESCRIPTION_COPIED', against: t.name, overlap: Math.round(overlap * 100) / 100, message: `Description overlaps ${Math.round(overlap * 100)}% with "${t.name}".` });
      }
    }
  }

  // Named items another game sells (its characters, pets, weapons by name).
  // Compared on every item, whatever pattern it was classified under: a pass's
  // description can match a keyword while its name is still their character.
  const theirItems = new Map();
  for (const t of teardowns) {
    for (const item of [...(t.monetization?.passList || []), ...(t.monetization?.productSample || [])]) {
      const n = normalizeName(item.name);
      if (isDistinctiveName(n)) theirItems.set(n, t.name);
    }
  }
  for (const item of blueprint.namedContent || []) {
    const n = normalizeName(item.name || item);
    if (theirItems.has(n)) {
      blocks.push({ code: 'NAMED_CONTENT_REUSED', item: item.name || item, against: theirItems.get(n), message: `"${item.name || item}" is sold by name in "${theirItems.get(n)}".` });
    }
  }

  for (const asset of blueprint.assets || []) {
    if (!ALLOWED_ASSET_SOURCES.has(asset.source)) {
      blocks.push({ code: 'ASSET_PROVENANCE', asset: asset.name || asset.path || '?', source: asset.source ?? null, message: `Asset source must be one of ${[...ALLOWED_ASSET_SOURCES].join(', ')}.` });
    } else if (asset.source === 'licensed' && !asset.licenceRef) {
      blocks.push({ code: 'ASSET_PROVENANCE', asset: asset.name || asset.path || '?', source: asset.source, message: 'A licensed asset needs a licenceRef.' });
    }
  }

  return { ok: blocks.length === 0, blocks, warnings };
}

module.exports = { checkOriginality, normalizeName, tokens, jaccard, levenshteinRatio, isDistinctiveName, GENERIC_TERMS, STORE_WORDS, ALLOWED_ASSET_SOURCES };
