#!/usr/bin/env python3
"""Offline field validation scorecard (FC-P05 independent CLI, stdlib only).

Read one permitted-floor validation JSON document and print placement counts,
optional per-capture metric error (requires positive metres_per_plan_unit and
plan coordinates), and optional repeat-pin drift for a named spot.

Minimal fixture run::

    python3 scripts/field_scorecard.py scripts/fixtures/fc-p05-synthetic-validation.json

Tests::

    python3 -m unittest scripts.test_field_scorecard
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from typing import Any, Mapping, Sequence


def _load_document(path: str | None) -> Mapping[str, Any]:
    source = sys.stdin if path is None or path == "-" else open(path, encoding="utf-8")
    try:
        data = json.load(source)
    finally:
        if source is not sys.stdin:
            source.close()
    if not isinstance(data, dict):
        raise ValueError("root JSON value must be an object")
    return data


def _spots_by_id(doc: Mapping[str, Any]) -> dict[str, Mapping[str, Any]]:
    spots = doc.get("spots")
    if not isinstance(spots, list):
        raise ValueError("spots must be a list")
    out: dict[str, Mapping[str, Any]] = {}
    for item in spots:
        if not isinstance(item, dict) or "id" not in item:
            raise ValueError("each spot must be an object with id")
        spot_id = str(item["id"])
        if spot_id in out:
            raise ValueError(f"duplicate spot: {spot_id}")
        out[spot_id] = item
    return out


def _plan_point(obj: Mapping[str, Any], key: str) -> tuple[float, float] | None:
    block = obj.get(key)
    if block is None:
        return None
    if not isinstance(block, dict) or "x" not in block or "y" not in block:
        raise ValueError(f"{key} must be an object with x and y")
    point = float(block["x"]), float(block["y"])
    if not all(math.isfinite(value) for value in point):
        raise ValueError(f"{key} must contain finite coordinates")
    return point


def _metres_per_plan_unit(doc: Mapping[str, Any]) -> float | None:
    raw = doc.get("metres_per_plan_unit")
    if raw is None:
        return None
    value = float(raw)
    if not math.isfinite(value) or value <= 0:
        return None
    return value


def _placement_verdict(capture: Mapping[str, Any]) -> str:
    verdict = capture.get("placement")
    if verdict not in ("correct", "confident_wrong", "uncertain", "unplaced"):
        raise ValueError(f"invalid placement verdict: {verdict!r}")
    return str(verdict)


def approximate_capture_distance_metres(
    capture: Mapping[str, Any],
    spot: Mapping[str, Any] | None,
    metres_per_plan_unit: float | None,
) -> float | None:
    if metres_per_plan_unit is None:
        return None
    if _placement_verdict(capture) == "unplaced":
        return None
    pin = _plan_point(capture, "placed_plan")
    if pin is None or spot is None:
        return None
    ref = _plan_point(spot, "reference_plan")
    if ref is None:
        return None
    dx = (pin[0] - ref[0]) * metres_per_plan_unit
    dy = (pin[1] - ref[1]) * metres_per_plan_unit
    return math.hypot(dx, dy)


def repeat_spot_drift_metres(
    doc: Mapping[str, Any],
    captures: Sequence[Mapping[str, Any]],
    metres_per_plan_unit: float | None,
) -> float | None:
    if metres_per_plan_unit is None:
        return None
    repeat_id = doc.get("repeat_spot_id")
    if not repeat_id:
        return None
    visits = [capture for capture in captures if capture.get("spot_id") == repeat_id]
    if len(visits) < 2:
        return None
    start, end = visits[0], visits[-1]
    if any(_placement_verdict(capture) != "correct" for capture in (start, end)):
        return None
    first = _plan_point(start, "placed_plan")
    second = _plan_point(end, "placed_plan")
    if first is None or second is None:
        return None
    dx = (second[0] - first[0]) * metres_per_plan_unit
    dy = (second[1] - first[1]) * metres_per_plan_unit
    return math.hypot(dx, dy)


def summarize(doc: Mapping[str, Any]) -> dict[str, Any]:
    spots = _spots_by_id(doc)
    captures_raw = doc.get("captures")
    if not isinstance(captures_raw, list):
        raise ValueError("captures must be a list")
    captures: list[Mapping[str, Any]] = []
    seen_capture_ids: set[str] = set()
    for item in captures_raw:
        if not isinstance(item, dict) or "id" not in item:
            raise ValueError("each capture must be an object with id")
        capture_id = str(item["id"])
        if capture_id in seen_capture_ids:
            raise ValueError(f"duplicate capture: {capture_id}")
        if str(item.get("spot_id", "")) not in spots:
            raise ValueError(f"unknown spot for capture: {capture_id}")
        seen_capture_ids.add(capture_id)
        captures.append(item)

    mppu = _metres_per_plan_unit(doc)
    counts = {"correct": 0, "confident_wrong": 0, "uncertain": 0, "unplaced": 0}
    per_capture: list[dict[str, Any]] = []

    for cap in captures:
        verdict = _placement_verdict(cap)
        counts[verdict] += 1
        spot = spots.get(str(cap.get("spot_id", "")))
        distance = approximate_capture_distance_metres(cap, spot, mppu)
        per_capture.append(
            {
                "capture_id": cap["id"],
                "placement": verdict,
                "approximate_distance_metres": distance,
            }
        )

    total = len(captures)
    drift = repeat_spot_drift_metres(doc, captures, mppu)

    return {
        "permitted_floor": doc.get("permitted_floor"),
        "total_captures": total,
        "correct_room_placements": counts["correct"],
        "confident_wrong_room": counts["confident_wrong"],
        "uncertain": counts["uncertain"],
        "unplaced": counts["unplaced"],
        "captures": per_capture,
        "repeat_spot_id": doc.get("repeat_spot_id"),
        "repeat_spot_drift_metres": drift,
        "metres_per_plan_unit": mppu,
    }


def format_report(summary: Mapping[str, Any]) -> str:
    lines = [
        f"Floor: {summary.get('permitted_floor')}",
        (
            "Correct-room placements / captures: "
            f"{summary['correct_room_placements']} / {summary['total_captures']}"
        ),
        f"Confident wrong-room: {summary['confident_wrong_room']}",
        f"Uncertain: {summary['uncertain']}",
        f"Unplaced: {summary['unplaced']}",
    ]
    if summary.get("repeat_spot_id"):
        drift = summary.get("repeat_spot_drift_metres")
        if drift is None:
            lines.append(
                f"Repeat spot {summary['repeat_spot_id']}: drift not scored (scale or trusted pins missing)"
            )
        else:
            lines.append(
                f"Repeat spot {summary['repeat_spot_id']} first↔return drift: {drift:.3f} m"
            )
    lines.append("Per-capture approximate distance (plan error, metres):")
    for row in summary["captures"]:
        dist = row["approximate_distance_metres"]
        if dist is None:
            dist_s = "—"
        else:
            dist_s = f"{dist:.3f} m"
        lines.append(f"  {row['capture_id']}: {row['placement']}, {dist_s}")
    return "\n".join(lines)


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Floorcam FC-P05 field validation scorecard")
    parser.add_argument(
        "json_path",
        nargs="?",
        default="-",
        help="validation JSON file (default: stdin)",
    )
    args = parser.parse_args(argv)
    try:
        doc = _load_document(None if args.json_path == "-" else args.json_path)
        summary = summarize(doc)
    except (OSError, json.JSONDecodeError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(format_report(summary))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())