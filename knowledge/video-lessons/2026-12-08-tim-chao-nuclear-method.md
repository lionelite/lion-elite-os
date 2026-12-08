# Tim Chao — "Importance of outreach" (the nuclear method)

- Source: TikTok @timchao.value, "Business Model Breakdown", 27 s, owner-supplied file 2026-12-08
- Transcript: reconstructed from the on-screen word-by-word captions (audio transcription was unavailable in the sandbox). Not committed in full; paraphrased below.
- Status: operational inference, not verified. Compliance: no dosing or human-use language; adopt freely.

## Summary

The creator sells AI services. He says one-channel outreach is not enough and describes a "nuclear method": run every channel at once and go to the furthest extent. Channels named: LinkedIn, e-mails, SMS, phone calls and ads. Beyond outbound he builds referral partners, publishes AI and LinkedIn content, and uses demo audits to show prospects what he can do. His claim: putting yourself out there on every channel is what makes the money.

## What we adopted (clinic peptides lane, 2026-12-08)

Baseline that day: 826 clinics e-mailed, 2 replies. E-mail alone is not converting.

| Channel | Implementation | Gate |
|---|---|---|
| E-mail | existing pipeline, unchanged (`routes/clinic-outreach-cron.js`) | live, owner-authorized |
| Calls | SDR scripts + voicemail + objections, catch-up list for clinics already e-mailed (`lib/outreach/clinic-multichannel.js`) | a person dials |
| LinkedIn | search link + connection note + follow-up message, sent by a person | automation forbidden (LinkedIn User Agreement) |
| SMS | audit link text, consented numbers only | TCPA prior express written consent; `SMS_SEND_ENABLED` |
| Demo audit | free savings audit, side-by-side with our price (`lib/outreach/clinic-savings-audit.js`) | needs `data/pricing/clinic-price-list.json` filled by owner |
| Referral partners | clinic customers + consultants, agencies, reps; codes, links, drafts, credit rule (`lib/outreach/clinic-referral-program.js`) | reward terms need owner approval; no send path added |
| Content | a week of LinkedIn posts + short-video scripts for clinic buyers (`lib/social/clinic-buyer-content.js`) | `SOCIAL_PUBLISH_ENABLED`, own accounts only |
| Ads | **not adopted**: research-only product ads are ineligible on Meta, Google, TikTok and LinkedIn (`lib/ads/ad-launch-plan.js`) | platform policy |

Not adopted for Pipeline/BuildPipeline yet; the owner chose clinic peptides first.
