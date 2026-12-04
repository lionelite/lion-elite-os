# clinic-health (clinic.health)

Is clinic outreach sending, and if not, why.

Status: **done**

```json
{
 "status": "healthy",
 "verdict": "ok",
 "summary": [
  "0 of 150 clinic e-mails accepted today (New York day).",
  "Last outreach run: 2026-12-03T19:57:24.478Z.",
  "Sending window is closed right now.",
  "Last error (run, 2026-11-20T15:10:51.336Z): Nominatim unreachable: Nominatim responded 429"
 ],
 "source": "https://lion-elite-os.onrender.com/health/outreach",
 "raw": {
  "ok": true,
  "status": "healthy",
  "reasons": [],
  "window": {
   "open": false,
   "window": "09:00-15:00 America/New_York",
   "reason": "outside the sending window 09:00-15:00 America/New_York",
   "minutesLeft": 0
  },
  "lastRunAt": "2026-12-03T19:57:24.478Z",
  "lastRun": {
   "run_id": "4fb12a60-cbf8-4356-a88a-39055f4ba831",
   "trigger": "supabase/pg_cron",
   "dry_run": false,
   "status": "completed",
   "discovered": 0,
   "qualified": 5,
   "sent": 4,
   "failed": 0,
   "started_at": "2026-12-03T19:50:41.211Z",
   "finished_at": "2026-12-03T19:57:24.478Z",
   "provider_blocked": null
  },
  "lastLiveRun": {
   "finished_at": "2026-12-03T19:57:24.478Z",
   "sent": 4,
   "qualified": 5
  },
  "sendsToday": 0,
  "acceptedToday": null,
  "remainingToday": null,
  "uncertainHeld": 0,
  "dailySendCap": 150,
  "scheduler": {
   "lastTickAt": "2026-12-03T20:50:00.126Z",
   "status": "ticked",
   "message": "25531"
  },
  "lastError": {
   "source": "run",
   "at": "2026-11-20T15:10:51.336Z",
   "message": "Nominatim unreachable: Nominatim responded 429"
  }
 }
}
```
