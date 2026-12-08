'use strict';

// Pure planning: compare the store the game expects with what is live on the
// experience, and decide what to create. Matching is by listing name, so a
// re-run never creates a second copy of an item.
//
// It never changes a live item. A live price or description that differs from
// the game's config is reported as drift for a human to resolve: a live price
// change affects real buyers, and Roblox limits how often prices can change.

function livePrice(item) {
  const info = item.priceInformation;
  return info && Number.isFinite(info.defaultPriceInRobux) ? info.defaultPriceInRobux : null;
}

function indexByName(liveItems, idField, kind) {
  const byName = new Map();
  const duplicates = [];
  for (const item of liveItems) {
    const name = String(item.name || '').trim();
    if (byName.has(name)) duplicates.push(`${kind} "${name}" (${byName.get(name)[idField]} and ${item[idField]})`);
    else byName.set(name, item);
  }
  return { byName, duplicates };
}

function planGroup(desired, liveItems, { idField, kind }) {
  const { byName, duplicates } = indexByName(liveItems, idField, kind);
  const steps = [];
  const ids = {};
  const wanted = new Set();
  for (const want of desired) {
    const name = String(want.name || '').trim();
    if (!name) throw new Error(`${kind} ${want.key} has no listing name`);
    if (!Number.isInteger(want.price) || want.price < 1) throw new Error(`${kind} ${want.key} has an invalid price`);
    wanted.add(name);
    const have = byName.get(name);
    if (!have) {
      steps.push({ kind, key: want.key, name, action: 'create', price: want.price, description: want.description });
      continue;
    }
    ids[want.key] = Number(have[idField]);
    const drift = [];
    const price = livePrice(have);
    if (price !== want.price) drift.push({ field: 'price', want: want.price, have: price });
    if ((have.description || '') !== (want.description || '')) drift.push({ field: 'description', want: want.description, have: have.description || '' });
    if (have.isForSale === false) drift.push({ field: 'isForSale', want: true, have: false });
    steps.push({ kind, key: want.key, name, action: drift.length ? 'drift' : 'ok', id: ids[want.key], drift });
  }
  const unmanaged = liveItems
    .filter((item) => !wanted.has(String(item.name || '').trim()))
    .map((item) => ({ kind, id: Number(item[idField]), name: item.name }));
  return { steps, ids, duplicates, unmanaged };
}

function planStore(desired, live) {
  const passes = planGroup(desired.passes || [], live.passes || [], { idField: 'gamePassId', kind: 'pass' });
  const products = planGroup(desired.products || [], live.products || [], { idField: 'productId', kind: 'product' });
  const duplicates = [...passes.duplicates, ...products.duplicates];
  return {
    steps: [...passes.steps, ...products.steps],
    ids: { passes: passes.ids, products: products.ids },
    unmanaged: [...passes.unmanaged, ...products.unmanaged],
    duplicates,
    // Two live items with one name make the match ambiguous: refuse rather than guess.
    blocked: duplicates.length > 0,
  };
}

function missingIds(desired, ids) {
  const missing = [];
  for (const p of desired.passes || []) if (!ids.passes[p.key]) missing.push(`pass:${p.key}`);
  for (const p of desired.products || []) if (!ids.products[p.key]) missing.push(`product:${p.key}`);
  return missing;
}

module.exports = { planStore, missingIds, livePrice };
