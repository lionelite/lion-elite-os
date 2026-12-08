# clinic-health (clinic.health)

Is clinic outreach sending, and if not, why.

Status: **done**

```json
{
 "status": "healthy",
 "verdict": "ok",
 "summary": [
  "149 of 150 clinic e-mails accepted today (New York day).",
  "Last outreach run: 2026-12-08T19:57:19.017Z.",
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
  "lastRunAt": "2026-12-08T19:57:19.017Z",
  "lastRun": {
   "run_id": "bf9a7cf8-cee1-401c-9c99-70cb6934ba18",
   "trigger": "supabase/pg_cron",
   "dry_run": false,
   "status": "completed",
   "discovered": 0,
   "qualified": 5,
   "sent": 4,
   "failed": 0,
   "started_at": "2026-12-08T19:50:04.283Z",
   "finished_at": "2026-12-08T19:57:19.017Z",
   "provider_blocked": null
  },
  "lastLiveRun": {
   "finished_at": "2026-12-08T19:57:19.017Z",
   "sent": 4,
   "qualified": 5
  },
  "sendsToday": 149,
  "acceptedToday": 149,
  "remainingToday": 1,
  "uncertainHeld": 0,
  "dailySendCap": 150,
  "scheduler": {
   "lastTickAt": "2026-12-08T20:50:00.152Z",
   "status": "ticked",
   "message": "46716"
  },
  "lastError": {
   "source": "run",
   "at": "2026-11-20T15:10:51.336Z",
   "message": "Nominatim unreachable: Nominatim responded 429"
  }
 }
}
```
