"""Unit tests for scripts/field_scorecard.py (stdlib only).

Run from repository root::

    python3 -m unittest scripts.test_field_scorecard
"""

from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

_SCRIPTS = Path(__file__).resolve().parent
if str(_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS))

from field_scorecard import approximate_capture_distance_metres, repeat_spot_drift_metres, summarize

REPO_ROOT = Path(__file__).resolve().parents[1]
FIXTURE = REPO_ROOT / "scripts" / "fixtures" / "fc-p05-synthetic-validation.json"


class SyntheticFixtureTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        with FIXTURE.open(encoding="utf-8") as handle:
            cls.doc = json.load(handle)
        cls.summary = summarize(cls.doc)

    def test_capture_counts(self) -> None:
        self.assertEqual(self.summary["total_captures"], 8)
        self.assertEqual(self.summary["correct_room_placements"], 5)
        self.assertEqual(self.summary["confident_wrong_room"], 1)
        self.assertEqual(self.summary["uncertain"], 1)
        self.assertEqual(self.summary["unplaced"], 1)

    def test_example_one_metre_error(self) -> None:
        spots = {s["id"]: s for s in self.doc["spots"]}
        cap = next(c for c in self.doc["captures"] if c["id"] == "cap-example-1m")
        mppu = self.doc["metres_per_plan_unit"]
        distance = approximate_capture_distance_metres(cap, spots[cap["spot_id"]], mppu)
        self.assertIsNotNone(distance)
        assert distance is not None
        self.assertAlmostEqual(distance, 1.0, places=6)

    def test_repeat_spot_half_metre_drift(self) -> None:
        mppu = self.doc["metres_per_plan_unit"]
        drift = repeat_spot_drift_metres(self.doc, self.doc["captures"], mppu)
        self.assertIsNotNone(drift)
        assert drift is not None
        self.assertAlmostEqual(drift, 0.5, places=6)

    def test_unplaced_return_is_not_replaced_by_a_middle_visit(self) -> None:
        captures = list(self.doc["captures"])
        return_visit = captures[-1]
        captures[-1] = {**return_visit, "placement": "unplaced"}
        captures.insert(1, {**return_visit, "id": "middle-repeat"})
        self.assertIsNone(repeat_spot_drift_metres(self.doc, captures, self.doc["metres_per_plan_unit"]))

    def test_duplicate_capture_cannot_inflate_denominator(self) -> None:
        with self.assertRaisesRegex(ValueError, "duplicate capture"):
            summarize({**self.doc, "captures": self.doc["captures"] + self.doc["captures"][:1]})

    def test_unplaced_has_no_distance(self) -> None:
        row = next(r for r in self.summary["captures"] if r["capture_id"] == "cap-unplaced")
        self.assertIsNone(row["approximate_distance_metres"])


class UnknownScaleTests(unittest.TestCase):
    def test_metrics_omitted_without_scale(self) -> None:
        with FIXTURE.open(encoding="utf-8") as handle:
            doc = json.load(handle)
        doc = dict(doc)
        doc["metres_per_plan_unit"] = None
        summary = summarize(doc)
        self.assertIsNone(summary["metres_per_plan_unit"])
        self.assertIsNone(summary["repeat_spot_drift_metres"])
        for row in summary["captures"]:
            self.assertIsNone(row["approximate_distance_metres"])

    def test_non_positive_scale_treated_as_unknown(self) -> None:
        with FIXTURE.open(encoding="utf-8") as handle:
            doc = json.load(handle)
        doc = dict(doc)
        doc["metres_per_plan_unit"] = 0
        summary = summarize(doc)
        self.assertIsNone(summary["repeat_spot_drift_metres"])


class DistanceMathTests(unittest.TestCase):
    def test_hypot_uses_scale(self) -> None:
        spot = {"reference_plan": {"x": 0.0, "y": 0.0}}
        cap = {"placement": "correct", "placed_plan": {"x": 3.0, "y": 4.0}}
        distance = approximate_capture_distance_metres(cap, spot, 2.0)
        self.assertAlmostEqual(distance, 10.0, places=9)
        self.assertIsNone(approximate_capture_distance_metres(cap, spot, None))


if __name__ == "__main__":
    unittest.main()