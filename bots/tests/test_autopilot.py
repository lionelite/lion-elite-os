import json
import tempfile
import unittest
from datetime import date
from pathlib import Path

from helpers import community

from lionbots import autopilot
from lionbots.bots import ops, shapewear, compliance, memecoin


class Due(unittest.TestCase):
    def test_cadences(self):
        mon, sat = date(2026, 12, 7), date(2026, 12, 5)
        self.assertTrue(autopilot.due({"every": "daily"}, sat))
        self.assertFalse(autopilot.due({"every": "weekday"}, sat))
        self.assertTrue(autopilot.due({"every": "weekday"}, mon))
        self.assertTrue(autopilot.due({"every": "mon"}, mon))
        self.assertFalse(autopilot.due({"every": "mon"}, sat))

    def test_needs_block_runs_on_made_up_inputs(self):
        self.assertEqual(autopilot.missing_needs({"needs": ["price"], "payload": {}}), ["price"])
        self.assertEqual(autopilot.missing_needs({"needs": ["price"], "payload": {"price": 49}}), [])
        self.assertEqual(autopilot.missing_needs({"needs": ["candidates"], "for_each_payload": []}), ["candidates"])

    def test_shipped_schedule_only_names_real_skills(self):
        from lionbots.community import discover
        skills = {s for cls in discover() for s in cls.skills()}
        cfg = json.loads(autopilot.CONFIG.read_text())
        for job in cfg["jobs"]:
            self.assertIn(job["skill"], skills, job["id"])


class RunDay(unittest.TestCase):
    def test_writes_reports_and_waits_honestly(self):
        with tempfile.TemporaryDirectory() as d:
            social = Path(d) / "social" / "2026-12-07"
            social.mkdir(parents=True)
            (social / "social-content.json").write_text(json.dumps({"brands": {"wellness": {"pieces": [
                {"id": "w1", "platforms": {"instagram": {"text": "Research terminology, translated. For laboratory research use only."}}}]}}}))
            cfg = Path(d) / "autopilot.json"
            cfg.write_text(json.dumps({"jobs": [
                {"id": "ops", "bot": "ops", "skill": "ops.status", "every": "daily"},
                {"id": "copy", "bot": "compliance", "skill": "compliance.check", "every": "daily", "source": "todays_social_posts"},
                {"id": "plan", "bot": "shapewear", "skill": "shapewear.launch_plan", "every": "mon", "payload": {}, "needs": ["price"]},
            ]}))
            import os
            os.environ["SOCIAL_CONTENT_DIR"] = str(Path(d) / "social")
            try:
                c = community([ops.OpsBot, shapewear.ShapewearBot, compliance.ComplianceBot])
                res = autopilot.run_day(c, date(2026, 12, 7), Path(d) / "out", config_path=cfg)
            finally:
                os.environ.pop("SOCIAL_CONTENT_DIR")
            status = {r["job"]: r["status"] for r in res["jobs"]}
            self.assertEqual(status["ops"], "done")
            self.assertEqual(status["plan"], "waiting")
            self.assertEqual(res["jobs"][1]["runs"], 1)  # one caption checked
            digest = (Path(d) / "out" / "README.md").read_text()
            self.assertIn("| [plan](plan.md) | waiting | Waiting on you: price. |", digest)
            self.assertIn("1 posts checked", digest)
            self.assertIn("Waiting for owner inputs", (Path(d) / "out" / "plan.md").read_text())


class MemeScan(unittest.TestCase):
    def test_scan_screens_promoted_solana_tokens(self):
        from helpers import FakeResponse, run
        boosts = [{"chainId": "solana", "tokenAddress": "A1"}, {"chainId": "base", "tokenAddress": "B1"},
                  {"chainId": "solana", "tokenAddress": "A2"}]
        pairs = {"A1": {"pairs": [{"chainId": "solana", "baseToken": {"symbol": "GOOD", "address": "A1"},
                                   "liquidity": {"usd": 80000}, "marketCap": 900000, "pairCreatedAt": 1}]},
                 "A2": {"pairs": [{"chainId": "solana", "baseToken": {"symbol": "THIN", "address": "A2"},
                                   "liquidity": {"usd": 900}, "marketCap": 50000, "pairCreatedAt": 1}]}}

        def opener(req, timeout=None):
            url = req.full_url
            if "token-boosts" in url:
                return FakeResponse(json.dumps(boosts).encode())
            q = url.split("q=")[-1]
            return FakeResponse(json.dumps(pairs[q]).encode())
        c = community([memecoin.MemeCoinBot])
        c.bots["memecoin"].context["opener"] = opener
        r = run(c, "memecoin.scan").result
        self.assertEqual(r["scanned"], 2)
        self.assertEqual([w["symbol"] for w in r["watchlist"]], ["GOOD"])
        self.assertIn("Never a buy signal", r["note"])


if __name__ == "__main__":
    unittest.main()
