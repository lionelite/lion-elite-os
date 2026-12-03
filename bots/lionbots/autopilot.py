"""Autopilot: run the bot team on a schedule and write what each produced.

`python -m lionbots autopilot [--date YYYY-MM-DD] [--out DIR] [--all]` reads
bots/autopilot.json, runs every job due today (New York calendar), and writes
one markdown report per job plus a digest to DIR (default bots/reports/<date>).

Honesty rules, the same as the rest of the bot team:
- A job waiting on owner facts ("needs") is reported as waiting. It is never
  run on invented inputs.
- A bot that cannot run (missing key, unreachable source) is reported as
  blocked with what would unblock it, never as "nothing found".
- Nothing here sends, posts or trades: every skill it can call already passed
  the guardrails at registration.
"""

from __future__ import annotations

import json
import os
from datetime import date, datetime
from pathlib import Path
from zoneinfo import ZoneInfo

from . import runner
from .paths import REPO_ROOT

NY = ZoneInfo("America/New_York")
DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
CONFIG = REPO_ROOT / "bots" / "autopilot.json"


def due(job: dict, day: date) -> bool:
    every = job.get("every", "daily")
    wd = DAYS[day.weekday()]
    if every == "daily":
        return True
    if every == "weekday":
        return wd not in ("sat", "sun")
    return wd in [d.strip() for d in str(every).split(",")]


def missing_needs(job: dict) -> list[str]:
    payload = job.get("payload") or {}
    if "for_each_payload" in job:
        return list(job.get("needs") or []) if not job["for_each_payload"] else []
    return [n for n in job.get("needs") or [] if payload.get(n) in (None, "", [], {})]


def todays_social_posts(day: date) -> list[dict]:
    """Captions from the daily social engine's output for `day`, if present."""
    path = Path(os.environ.get("SOCIAL_CONTENT_DIR", REPO_ROOT / "content" / "generated")) / day.isoformat() / "social-content.json"
    if not path.exists():
        return []
    data = json.loads(path.read_text())
    out = []
    for brand_key, brand in (data.get("brands") or {}).items():
        for piece in brand.get("pieces") or []:
            for platform, body in (piece.get("platforms") or {}).items():
                text = body.get("text") if isinstance(body, dict) else None
                if text:
                    out.append({"text": text, "mode": "research-only" if brand_key == "wellness" else "coaching",
                                "require_disclaimer": brand_key == "wellness", "_label": f"{piece.get('id')} / {platform}"})
    return out


def payloads_for(job: dict, cfg: dict, day: date, digest_text: str = "") -> list[tuple[str, dict]]:
    base = dict(job.get("payload") or {})
    if job.get("for_each"):
        return [(item, {**base, ("term" if "literature" in job["skill"] else "intervention"): item})
                for item in cfg.get(job["for_each"]) or []]
    if "for_each_payload" in job:
        return [(str(p.get("name") or i), {**base, **p}) for i, p in enumerate(job["for_each_payload"])]
    if job.get("source") == "todays_social_posts":
        return [(p.pop("_label"), p) for p in todays_social_posts(day)]
    if job.get("source") == "week_digest":
        prompt = ("You are the operations partner for Lion Elite Wellness (research peptides), Lion Elite Beauty "
                  "(coaching, shapewear in prelaunch) and BuildPipeline (AI growth agency). Below are this week's bot "
                  "reports. Name the three moves most likely to add revenue this week, each with the report line it "
                  "rests on. Use only facts in the reports; say plainly where a report shows nothing happened.\n\n"
                  + digest_text[:60_000])
        return [("brief", {"prompt": prompt})]
    if job["skill"] == "brand_alex.week_plan":
        base.setdefault("start", day.isoformat())
    return [("", base)]


def run_skill(community, skill: str, payload: dict):
    task = community.submit(skill, payload)
    if task.status == "queued":
        claimed = community.store.claim([task.skill], community.owner[task.skill])
        task = runner.run_task(community, claimed) if claimed else community.store.get(task.id)
    return task


def _fmt(task) -> str:
    if task.status == "done":
        return "```json\n" + json.dumps(task.result, indent=1, default=str)[:20_000] + "\n```"
    return f"**{task.status}**: {task.error or 'no detail'}"


def run_day(community, day: date | None = None, out_dir: Path | None = None, run_all: bool = False,
            config_path: Path = CONFIG) -> dict:
    day = day or datetime.now(NY).date()
    cfg = json.loads(Path(config_path).read_text())
    out_dir = Path(out_dir or REPO_ROOT / "bots" / "reports" / day.isoformat())
    out_dir.mkdir(parents=True, exist_ok=True)
    rows, sections = [], []
    jobs = cfg.get("jobs") or []
    # The revenue brief reads every other report, so it runs last.
    jobs = sorted(jobs, key=lambda j: j.get("source") == "week_digest")
    for job in jobs:
        if not (run_all or due(job, day)):
            continue
        need = missing_needs(job)
        if need:
            status, body = "waiting", f"Waiting for owner inputs in bots/autopilot.json: {', '.join(need)}."
            parts = []
        else:
            parts = payloads_for(job, cfg, day, digest_text="\n\n".join(sections))
            if not parts:
                status, body = "skipped", "Nothing to run today (no input found)."
            else:
                results = []
                for label, payload in parts:
                    t = run_skill(community, job["skill"], payload)
                    results.append((label, t))
                statuses = {t.status for _, t in results}
                status = "done" if statuses == {"done"} else ("blocked" if "blocked" in statuses else
                                                              ("failed" if "failed" in statuses else ",".join(sorted(statuses))))
                body = "\n\n".join((f"### {label}\n\n" if label else "") + _fmt(t) for label, t in results)
        report = f"# {job['id']} ({job['skill']})\n\n{job.get('why', '')}\n\nStatus: **{status}**\n\n{body}\n"
        (out_dir / f"{job['id']}.md").write_text(report)
        rows.append({"job": job["id"], "bot": job["bot"], "status": status, "runs": len(parts)})
        sections.append(report)
    digest = [f"# Bot autopilot, {day.isoformat()}", "", "| Job | Bot | Status | Runs |", "|---|---|---|---|"]
    digest += [f"| [{r['job']}]({r['job']}.md) | {r['bot']} | {r['status']} | {r['runs']} |" for r in rows]
    (out_dir / "README.md").write_text("\n".join(digest) + "\n")
    return {"date": day.isoformat(), "out": str(out_dir), "jobs": rows}
