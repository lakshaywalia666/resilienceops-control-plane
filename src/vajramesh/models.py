from __future__ import annotations

from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from typing import Any
from uuid import uuid4


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def new_id(prefix: str) -> str:
    return f"{prefix}_{uuid4().hex[:12]}"


@dataclass(frozen=True)
class Event:
    timestamp: str
    cluster: str
    namespace: str
    service: str
    event_type: str
    source: str
    event_id: str = field(default_factory=lambda: new_id("evt"))
    workload_identity: str | None = None
    trace_id: str | None = None
    commit: str | None = None
    image_digest: str | None = None
    attributes: dict[str, Any] = field(default_factory=dict)

    @classmethod
    def from_dict(cls, value: dict[str, Any]) -> "Event":
        required = ("timestamp", "cluster", "namespace", "service", "event_type", "source")
        missing = [key for key in required if not value.get(key)]
        if missing:
            raise ValueError(f"missing required event fields: {', '.join(missing)}")
        try:
            datetime.fromisoformat(str(value["timestamp"]).replace("Z", "+00:00"))
        except ValueError as exc:
            raise ValueError("timestamp must be ISO-8601") from exc
        attributes = value.get("attributes", {})
        if not isinstance(attributes, dict):
            raise ValueError("attributes must be an object")
        allowed = {field.name for field in cls.__dataclass_fields__.values()}
        unknown = set(value) - allowed
        if unknown:
            raise ValueError(f"unknown event fields: {', '.join(sorted(unknown))}")
        return cls(**value)

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


@dataclass(frozen=True)
class ActionRequest:
    agent: str
    requested_action: str
    target: str
    evidence: list[str]
    confidence: float
    target_revision: str | None = None

    @classmethod
    def from_dict(cls, value: dict[str, Any]) -> "ActionRequest":
        required = ("agent", "requested_action", "target", "evidence", "confidence")
        missing = [key for key in required if key not in value]
        if missing:
            raise ValueError(f"missing action fields: {', '.join(missing)}")
        allowed = {field.name for field in cls.__dataclass_fields__.values()}
        unknown = set(value) - allowed
        if unknown:
            raise ValueError(f"unknown action fields: {', '.join(sorted(unknown))}")
        if not isinstance(value["evidence"], list) or not value["evidence"]:
            raise ValueError("evidence must be a non-empty list")
        confidence = float(value["confidence"])
        if not 0 <= confidence <= 1:
            raise ValueError("confidence must be between 0 and 1")
        return cls(**{**value, "confidence": confidence})


@dataclass(frozen=True)
class PolicyDecision:
    verdict: str
    risk: str
    reasons: list[str]
    approval_required: bool

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)
