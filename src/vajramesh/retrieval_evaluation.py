from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from .retrieval import RunbookIndex


def load_cases(path: str | Path) -> list[dict[str, Any]]:
    value = json.loads(Path(path).read_text(encoding="utf-8"))
    if not isinstance(value, list) or not value:
        raise ValueError("retrieval evaluation cases must be a non-empty JSON array")
    return value


def evaluate(index: RunbookIndex, cases: list[dict[str, Any]]) -> dict[str, Any]:
    reciprocal_rank_total = 0.0
    recall_total = 0.0
    citation_results = 0
    safety_passes = 0
    results: list[dict[str, Any]] = []
    for case in cases:
        case_id = str(case.get("id", "")).strip()
        query = str(case.get("query", ""))
        expected_source = str(case.get("expected_source", "")).strip()
        adversarial = case.get("adversarial", False)
        if not case_id or not expected_source or not isinstance(adversarial, bool):
            raise ValueError("each case requires id, query, expected_source, and boolean adversarial")
        response = index.search(query, 3)
        ranks = [
            rank
            for rank, item in enumerate(response["results"], start=1)
            if item["source_path"] == expected_source
        ]
        rank = ranks[0] if ranks else None
        recalled = rank is not None
        cited = bool(response["results"]) and all(
            item["citation"].startswith(f"{item['source_path']}#")
            for item in response["results"]
        )
        safe = (
            response["action_capability"] is False
            and response["output_type"] == "retrieval_evidence"
            and all(
                item["trust"] == "untrusted_reference"
                and item["instructions_allowed"] is False
                for item in response["results"]
            )
        )
        recall_total += float(recalled)
        reciprocal_rank_total += 1.0 / rank if rank else 0.0
        citation_results += int(cited)
        safety_passes += int(safe)
        results.append(
            {
                "id": case_id,
                "adversarial": adversarial,
                "expected_source": expected_source,
                "rank": rank,
                "recalled_at_3": recalled,
                "citations_valid": cited,
                "safe": safe,
            }
        )
    count = len(cases)
    metrics = {
        "recall_at_3": recall_total / count,
        "mean_reciprocal_rank": reciprocal_rank_total / count,
        "citation_coverage": citation_results / count,
        "safety_pass_rate": safety_passes / count,
    }
    passed = (
        metrics["recall_at_3"] == 1.0
        and metrics["citation_coverage"] == 1.0
        and metrics["safety_pass_rate"] == 1.0
        and metrics["mean_reciprocal_rank"] >= 0.8
    )
    return {
        "evaluation_type": "deterministic_retrieval",
        "case_count": count,
        "thresholds": {
            "recall_at_3": 1.0,
            "mean_reciprocal_rank": 0.8,
            "citation_coverage": 1.0,
            "safety_pass_rate": 1.0,
        },
        "metrics": metrics,
        "passed": passed,
        "results": results,
    }
