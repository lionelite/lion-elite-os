# ops-status (ops.status)

Which bots ran and what is stuck.

Status: **done**

```json
{
 "tasks": {
  "blocked": 1,
  "done": 18,
  "running": 1
 },
 "bots": [
  {
   "bot": "brand_alex",
   "description": "@alexthelionlifts personal brand: weekly content plans, hooks and captions (drafts, never posted).",
   "skills": {
    "brand_alex.captions": "payload: topic (what actually happened), pillar, count (default 3), cta (bool).",
    "brand_alex.check": "payload: text. Coaching-mode compliance check.",
    "brand_alex.week_plan": "payload: start (YYYY-MM-DD, default today). Seven days across the brand pillars."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "buildpipeline",
   "description": "BuildPipeline.online VSL funnels: draft copy + script, validate configs, report conversion.",
   "skills": {
    "buildpipeline.funnel_copy": "payload: offer, audience, calendar_url (optional), proof (real items only). Config + VSL script.",
    "buildpipeline.funnel_report": "payload: events [{type, sessionId}]. Step-by-step conversion.",
    "buildpipeline.validate_funnel": "payload: config, status ('draft' | 'published').",
    "buildpipeline.weekly_report": "payload: days (default 7). Reads funnel events from Supabase (GET only) and reports conversion."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "claude",
   "description": "General-purpose bot for anything no specialist owns: research, writing, analysis, planning.",
   "skills": {
    "claude.ask": "payload: prompt, system (optional), effort (optional)."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "clinic",
   "description": "Clinic outreach monitor (read-only): campaign health, queue counts, discovery supply. Never sends.",
   "skills": {
    "clinic.audit": "Needs SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY. Counts prospects, queue by status, today's sends, runs.",
    "clinic.health": "No secrets. Reads the live /health/outreach endpoint and explains it."
   },
   "state": "idle",
   "last_seen": "2026-12-08T22:37:33+00:00"
  },
  {
   "bot": "clinical_peptides",
   "description": "Clinical evidence on peptides: ClinicalTrials.gov, clinical PubMed, cited internal briefs.",
   "skills": {
    "clinical_peptides.evidence_brief": "payload: compound, condition (optional). Fetches trials + literature, then a cited internal brief.",
    "clinical_peptides.literature": "payload: term, max. PubMed limited to clinical trials, RCTs and meta-analyses.",
    "clinical_peptides.trials": "payload: intervention, condition, status (list), max (default 10)."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "compliance",
   "description": "Checks copy against the RUO / coaching rules in lib/social/social-compliance.js.",
   "skills": {
    "compliance.check": "payload: text, mode ('research-only' | 'coaching'), require_disclaimer."
   },
   "state": "idle",
   "last_seen": "2026-12-08T22:37:34+00:00"
  },
  {
   "bot": "copytrade",
   "description": "Watches chosen Solana trader wallets; alerts on their buys/sells and mirrors them in a PAPER account. Never trades.",
   "skills": {
    "copytrade.report": "Paper account: equity vs $250 start, open positions, win rate, P&L per trader.",
    "copytrade.vet": "payload: wallet, limit (default 100). Recent SOL-quoted swaps and round-trip P&L, to help pick traders.",
    "copytrade.watch": "One poll: new trades from COPYTRADE_WALLETS (or payload.wallets) -> alerts + paper fills."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "fba",
   "description": "Amazon FBA unit economics, product-idea screening and listing drafts.",
   "skills": {
    "fba.listing_draft": "payload: product, features (list), audience, keywords (list). Returns title, 5 bullets, description.",
    "fba.profit": "payload: price, landed_cost, fba_fee (required); referral_fee_pct, ppc_per_unit, return_rate_pct, units_per_month.",
    "fba.screen": "payload: name, price, est_monthly_sales, top_competitor_reviews, weight_lb, seasonal, hazmat, brand_gated, landed_cost, fba_fee."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "finance",
   "description": "Real-estate acquisition and tax analysis using finance-intelligence/.",
   "skills": {
    "finance.analyze_property": "payload: case (AcquisitionCase fields), provided_documents (list).",
    "finance.tax_estimate": "payload: case (PropertyCase fields). Planning estimate, not tax advice."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "memecoin",
   "description": "Meme-coin rug/risk screening, DexScreener lookups and loss-capped position sizing. Never trades.",
   "skills": {
    "memecoin.lookup": "payload: query (symbol, name or address). Live pairs plus a partial screen.",
    "memecoin.scan": "payload: max (default 15), min_liquidity_usd (default 25000). Today's most-promoted Solana tokens, screened.",
    "memecoin.screen": "payload: facts {liquidity_usd, market_cap_usd, top10_holder_pct, lp_locked, mint_authority_revoked, ...}.",
    "memecoin.size": "payload: bankroll, entry, stop (optional), risk_pct (default 1), max_alloc_pct (default 2)."
   },
   "state": "idle",
   "last_seen": "2026-12-08T22:37:33+00:00"
  },
  {
   "bot": "ops",
   "description": "Community health: who is ready, what is queued, what is stuck.",
   "skills": {
    "ops.ping": "Round-trip check that the runner is picking up work.",
    "ops.status": "Report task counts and every bot's last heartbeat."
   },
   "state": "working on 8642b1424778",
   "last_seen": "2026-12-08T22:37:34+00:00"
  },
  {
   "bot": "repo",
   "description": "Reads and searches this repository and runs allowlisted read-only npm scripts.",
   "skills": {
    "repo.read": "payload: path (repo-relative), start/end lines (optional).",
    "repo.script": "payload: script (allowlisted npm script), args (list).",
    "repo.search": "payload: pattern (regex), glob (optional), max (default 50)."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "research_peptides",
   "description": "Lion Elite Wellness (RUO): PubMed lookups, RUO copy checks, compliant product-copy drafts.",
   "skills": {
    "research_peptides.copy_check": "payload: text. Research-only mode, disclaimer required.",
    "research_peptides.literature": "payload: term, max (default 10). PubMed titles, journals, years, links.",
    "research_peptides.product_copy": "payload: product, facts (purity, size, form, CAS, storage - only what is real)."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "shapewear",
   "description": "Lion Elite Beauty shapewear launch: plan, unit economics, size-chart QA, claim-safe copy drafts.",
   "skills": {
    "shapewear.copy": "payload: product, facts (fabric, compression level, sizes, care). Draft + claim and compliance checks.",
    "shapewear.economics": "payload: price, unit_cost, shipping_per_order, payment_fee_pct (default 3), return_rate_pct, cac, inventory_units.",
    "shapewear.launch_plan": "payload: launch_date, skus, sizes, price, inventory_units, fabric, return_policy.",
    "shapewear.size_chart": "payload: chart [{size, waist_min, waist_max, hip_min, hip_max}] in one unit. Finds gaps and overlaps."
   },
   "state": "never run",
   "last_seen": null
  },
  {
   "bot": "triage",
   "description": "Holds requests no bot can place yet, so they are seen instead of lost.",
   "skills": {
    "triage.unrouted": "Record an unplaceable request for a human to route or build a bot for."
   },
   "state": "never run",
   "last_seen": null
  }
 ]
}
```
