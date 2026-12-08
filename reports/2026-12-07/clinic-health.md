# clinic-health (clinic.health)

Is clinic outreach sending, and if not, why.

Status: **done**

```json
{
 "status": "healthy",
 "verdict": "ok",
 "summary": [
  "150 of 150 clinic e-mails accepted today (New York day).",
  "Last outreach run: 2026-12-07T19:59:50.384Z.",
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
  "lastRunAt": "2026-12-07T19:59:50.384Z",
  "lastRun": {
   "run_id": "6f51b3ad-841a-480f-a27b-5f85ef29192c",
   "trigger": "supabase/pg_cron",
   "dry_run": false,
   "status": "completed",
   "discovered": 0,
   "qualified": 4,
   "sent": 4,
   "failed": 0,
   "started_at": "2026-12-07T19:52:13.055Z",
   "finished_at": "2026-12-07T19:59:50.384Z",
   "provider_blocked": null
  },
  "lastLiveRun": {
   "finished_at": "2026-12-07T19:59:50.384Z",
   "sent": 4,
   "qualified": 4
  },
  "sendsToday": 150,
  "acceptedToday": 150,
  "remainingToday": 0,
  "uncertainHeld": 0,
  "dailySendCap": 150,
  "scheduler": {
   "lastTickAt": "2026-12-07T20:50:00.240Z",
   "status": "ticked",
   "message": "42283"
  },
  "lastError": {
   "source": "run",
   "at": "2026-11-20T15:10:51.336Z",
   "message": "Nominatim unreachable: Nominatim responded 429"
  }
 }
}
```
