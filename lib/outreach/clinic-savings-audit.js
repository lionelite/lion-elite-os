'use strict';

/**
 * Free clinic savings audit: the "demo audit" from the nuclear method (Tim Chao,
 * 2026-12-08), adapted to peptide supply.
 *
 * A clinic sends what it buys now (product, size, quantity, price paid). We send
 * back a side-by-side with our price on each line and the total saved. It is the
 * offer every channel points to: the e-mail already asks for "one product you
 * order now", the call script and LinkedIn message ask for the audit form.
 *
 * Our prices come from data/pricing/clinic-price-list.json, which the owner keeps.
 * The audit refuses to invent a number: a line with no matching price is listed
 * as "quote to follow", never priced from a guess, and an empty price list makes
 * the whole report `ready: false`.
 *
 * Copy uses only the owner's framework and is RUO-validated. Nothing is sent.
 */

const fs = require('fs');
const path = require('path');
const { validateContent, RESEARCH_DISCLAIMER_PHRASE } = require('../social/social-compliance');
const { validatePeptideCoa } = require('../credentials/validate');

const DEFAULT_PRICE_LIST = path.join(__dirname, '..', '..', 'data', 'pricing', 'clinic-price-list.json');
const DEFAULT_COA_DIR = path.join(__dirname, '..', '..', 'data', 'coa');

const clean = v => String(v || '').replace(/\s+/g, ' ').trim();
const norm = v => clean(v).toLowerCase().replace(/[^a-z0-9]+/g, '');
const money = n => `$${Number(n).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;

function loadPriceList(file = DEFAULT_PRICE_LIST) {
  try {
    const parsed = JSON.parse(fs.readFileSync(file, 'utf8'));
    return Array.isArray(parsed.items) ? parsed.items : [];
  } catch {
    return [];
  }
}

/**
 * Lab COAs, one JSON per lot (data/coa). Only records that pass
 * validatePeptideCoa() are returned: a COA a clinic sees is a lab record, so a
 * placeholder, an expired retest date or a sub-98% lot is never attached.
 */
function loadCoas(dir = DEFAULT_COA_DIR, { now = new Date() } = {}) {
  let files = [];
  try { files = fs.readdirSync(dir).filter(f => f.endsWith('.json')); } catch { return []; }
  return files.map((f) => {
    try { return JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); } catch { return null; }
  }).filter(r => r && validatePeptideCoa(r).valid && !(new Date(r.retestDate) <= now));
}

/** Newest valid COA for a product (and size, when the COA records one). */
function findCoa(coas, line) {
  const product = norm(line.product);
  const size = norm(line.size);
  return coas
    .filter(c => norm(c.productName) === product && (!c.size || !size || norm(c.size) === size))
    .sort((a, b) => String(b.lab.reportDate).localeCompare(String(a.lab.reportDate)))[0] || null;
}

function coaSummary(c) {
  if (!c) return null;
  return {
    lot: c.lot, purityPercent: Number(c.purityPercent), purityMethod: c.purityMethod,
    lab: c.lab.name, independent: c.lab.independent === true, reportId: c.lab.reportId,
    reportDate: c.lab.reportDate, reportUrl: c.lab.reportUrl || null,
  };
}

/** Match on product + size, ignoring case, spaces and punctuation ("BPC-157 10mg" = "bpc157 10 mg"). */
function findPrice(priceList, line) {
  const key = norm(`${line.product}${line.size || ''}`);
  const productOnly = norm(line.product);
  const exact = priceList.find(p => norm(`${p.product}${p.size || ''}`) === key);
  if (exact || line.size) return exact || null;
  // No size given: price it only when we sell exactly one size of that product.
  // Picking one of several sizes would be a guess.
  const sameProduct = priceList.filter(p => norm(p.product) === productOnly);
  return sameProduct.length === 1 ? sameProduct[0] : null;
}

/**
 * @param {object} input { businessName, lines: [{ product, size, quantity, unitPrice }] }
 * @param {object} opts  { priceList }
 */
function buildSavingsAudit(input = {}, { priceList = loadPriceList(), coas = loadCoas() } = {}) {
  const businessName = clean(input.businessName);
  if (!businessName) throw new Error('businessName is required.');
  const lines = (input.lines || []).filter(l => clean(l.product));
  if (!lines.length) throw new Error('at least one product line is required.');

  const rows = lines.map((l) => {
    const quantity = Math.max(1, Number(l.quantity) || 1);
    const theirs = Number(l.unitPrice);
    // A line priced per box ("unit": "box") is compared with our box price;
    // anything else is per vial.
    const perBox = clean(l.unit).toLowerCase() === 'box';
    const match = findPrice(priceList, l);
    const ourPrice = match && Number(perBox ? match.boxPrice : match.unitPrice);
    if (!match || !(ourPrice > 0)) {
      return { product: clean(l.product), size: clean(l.size) || null, unit: perBox ? 'box' : 'vial', quantity, theirUnit: theirs > 0 ? theirs : null, ourUnit: null, saved: null, status: 'quote_to_follow' };
    }
    const ours = ourPrice;
    const saved = theirs > 0 ? Number(((theirs - ours) * quantity).toFixed(2)) : null;
    return { product: clean(l.product), size: clean(l.size) || clean(match.size) || null, unit: perBox ? 'box' : 'vial', quantity, theirUnit: theirs > 0 ? theirs : null, ourUnit: ours, saved, status: theirs > 0 ? (saved > 0 ? 'saves' : 'no_saving') : 'priced' };
  });

  for (const r of rows) r.coa = coaSummary(findCoa(coas, r));
  const priced = rows.filter(r => r.saved !== null);
  const totalSaved = Number(priced.reduce((s, r) => s + Math.max(0, r.saved), 0).toFixed(2));
  const ready = priceList.length > 0 && rows.some(r => r.ourUnit !== null);

  const coaLine = (r) => {
    if (!r.coa) return '';
    const who = r.coa.independent ? `independent lab ${r.coa.lab}` : r.coa.lab;
    const link = r.coa.reportUrl ? ` (${r.coa.reportUrl})` : '';
    return `\n  COA: lot ${r.coa.lot}, ${r.coa.purityPercent}% purity by ${r.coa.purityMethod}, ${who}, report ${r.coa.reportId}${link}`;
  };
  const table = rows.map(r => {
    // Product name only: the RUO validator reads a vial size ("10 mg") as dosing
    // language, so sizes stay in `rows` for our records and out of the clinic copy.
    const label = r.unit === 'box' ? `${r.product} (box of 10)` : r.product;
    if (r.status === 'quote_to_follow') return `- ${label} x${r.quantity}: quote to follow${coaLine(r)}`;
    const theirs = r.theirUnit !== null ? `you pay ${money(r.theirUnit)}` : 'your price not given';
    const saving = r.saved > 0 ? `, you save ${money(r.saved)}` : '';
    return `- ${label} x${r.quantity}: ${theirs}, our price ${money(r.ourUnit)}${saving}${coaLine(r)}`;
  });

  const headline = totalSaved > 0
    ? `${businessName} would save ${money(totalSaved)} on this order with Lion Elite Wellness.`
    : `Here is our price on each product ${businessName} buys now.`;

  const body = [
    `Hi ${businessName} team,`,
    `Thanks for sending your order. Here is your free savings audit.`,
    headline,
    table.join('\n'),
    `Every product is the highest quality, 100% made in the USA, at the best prices in the industry. We want to work with ${businessName} for the long term, in a way that works well for both of us.`,
    `Want us to set up your first order at these prices? Just reply and we'll take care of it.`,
    `Everything we supply is labeled for ${RESEARCH_DISCLAIMER_PHRASE}.`,
    `Best,\nLion Elite Wellness\nhttps://lionelitewellness.com`,
  ].join('\n\n');

  const compliance = validateContent({ text: body, complianceMode: 'research-only', requireDisclaimer: true });
  return {
    businessName,
    subject: totalSaved > 0 ? `${businessName}: your savings audit (${money(totalSaved)} saved)` : `${businessName}: your savings audit`,
    body,
    rows,
    totalSaved,
    coaCoverage: { withCoa: rows.filter(r => r.coa).length, without: rows.filter(r => !r.coa).map(r => r.product) },
    ready,
    notReadyReason: ready ? null : 'Price list is empty or has no matching products: fill data/pricing/clinic-price-list.json.',
    compliance,
    approved: compliance.approved && ready,
  };
}

/** Questions for the audit intake form (any channel can link to it). */
const AUDIT_FORM_FIELDS = Object.freeze([
  { id: 'businessName', label: 'Clinic name', required: true },
  { id: 'contactName', label: 'Your name', required: true },
  { id: 'email', label: 'Best e-mail for the audit', required: true },
  { id: 'phone', label: 'Phone', required: false },
  { id: 'lines', label: 'Products you order now: product, size, quantity per month, price you pay', required: true },
  { id: 'smsConsent', label: 'Yes, Lion Elite Wellness may text me about my audit and offers at this number. Consent is not a condition of purchase. Msg and data rates may apply. Reply STOP to opt out.', required: false, type: 'checkbox' },
]);

module.exports = { DEFAULT_PRICE_LIST, DEFAULT_COA_DIR, loadPriceList, loadCoas, findCoa, findPrice, buildSavingsAudit, AUDIT_FORM_FIELDS };
