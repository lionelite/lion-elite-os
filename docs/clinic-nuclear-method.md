# Clinic "nuclear method" — multichannel outreach

Owner request 2026-12-08: implement everything from Tim Chao's nuclear-method video for the clinic peptides lane. Lesson: `knowledge/video-lessons/2026-12-08-tim-chao-nuclear-method.md`.

All four modules are **generation only**. None of them sends, posts, pays or writes to the database. Live e-mail stays on the existing pipeline and its controls.

## Cadence per clinic (day 0 = first e-mail)

| Day | Channel | Who | Goal |
|---|---|---|---|
| 0 | E-mail 1 | pipeline | intro + price-check offer |
| 1 | Call 1 | SDR | reach the buyer, offer the free savings audit |
| 2 | LinkedIn connect | person | owner / medical director |
| 3 | E-mail 2 | pipeline | quality + price |
| 4 | SMS | person | audit link, **consented numbers only** |
| 5 | Call 2 | SDR | second attempt, voicemail |
| 7 | E-mail 3 | pipeline | close the loop |
| 8 | LinkedIn message | person | audit offer once connected |
| 10 | Call 3 | SDR | last call, ask for a referral |

A reply, opt-out, suppression or booked meeting stops every channel.

## Modules

- `lib/outreach/clinic-multichannel.js` — `planClinic`, `dailyTasks`, `catchUpCalls`, `callScript`, `linkedinDraft`, `smsDraft`.
- `lib/outreach/clinic-savings-audit.js` — `buildSavingsAudit` + `AUDIT_FORM_FIELDS` (includes a TCPA-style SMS consent checkbox, which is how a clinic's number becomes textable).
- `lib/outreach/clinic-referral-program.js` — `PROPOSED_TERMS` (not owner-approved), `PARTNER_TYPES`, `referralLink`, `customerReferralAsk`, `partnerInvite`, `creditForOrder`.
- `lib/social/clinic-buyer-content.js` — `weekOfContent()`, a LinkedIn post and a short-video script per day.

## Rules that hold, and why

- **SMS** needs a recorded consent `{granted, at, source}`. A bare `true` is refused because it carries no evidence. Cold texting clinics stays prohibited (TCPA).
- **LinkedIn** is manual. The module builds the search link and the text; a person sends it.
- **Ads**: research-only product ads are refused on Meta, Google, TikTok and LinkedIn. LinkedIn was added to the gate in this change.
- **Copy** uses only the owner's five-point framework and is RUO-validated. Vial sizes ("10 mg") are kept out of clinic-facing text because the validator reads them as dosing language.
- **Audit prices** come only from `data/pricing/clinic-price-list.json`. A product with no price is shown as "quote to follow", never guessed.

## Owner actions to go live

1. ~~Fill `data/pricing/clinic-price-list.json`~~ Done 2026-12-08 from the owner price list (59 products, per vial and per box of 10).
2. Approve or change `PROPOSED_TERMS` in the referral module.
3. Give the SDR the catch-up call list and a callback number.
4. Decide where the audit form lives (storefront page or a hosted form).
