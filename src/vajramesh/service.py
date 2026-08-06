from __future__ import annotations

from typing import Any

from .engine import IncidentEngine, RootCauseRanker
from .models import ActionRequest, Event
from .policy import PolicyEvaluator, policy_from_environment
from .store import Store


class VajraMeshService:
    def __init__(self, store: Store, policy: PolicyEvaluator | None = None) -> None:
        self.store = store
        self.incidents = IncidentEngine()
        self.ranker = RootCauseRanker()
        self.policy = policy or policy_from_environment()

    def ingest(self, payload: dict[str, Any]) -> dict[str, Any]:
        with self.store.serialized():
            event = Event.from_dict(payload)
            inserted = self.store.save_event(event)
            if not inserted:
                existing = self.store.incident_for_event(event.event_id)
                if existing:
                    return {
                        "event_id": event.event_id,
                        "incident_id": existing["incident_id"],
                        "incident_created": False,
                        "duplicate": True,
                    }
            key = self.incidents.correlation_key(event)
            incident = self.store.find_active_incident(key)
            created = incident is None
            if created:
                incident = self.store.create_incident(
                    key, self.incidents.title(event), self.incidents.severity(event)
                )
            assert incident is not None
            self.store.attach_event(incident["incident_id"], event.event_id)
            events = self.store.events_for_incident(incident["incident_id"])
            self.store.replace_hypotheses(incident["incident_id"], self.ranker.rank(events))
            return {
                "event_id": event.event_id,
                "incident_id": incident["incident_id"],
                "incident_created": created,
                "duplicate": False,
            }

    def request_remediation(self, incident_id: str, payload: dict[str, Any]) -> dict[str, Any]:
        incident = self.store.get_incident(incident_id)
        if not incident:
            raise LookupError("incident not found")
        request = ActionRequest.from_dict(payload)
        known_evidence = {event["event_id"] for event in incident["events"]}
        unknown = set(request.evidence) - known_evidence
        if unknown:
            raise ValueError(f"evidence is not linked to incident: {', '.join(sorted(unknown))}")
        decision = self.policy.evaluate(request, incident["status"])
        status = "awaiting_approval" if decision.approval_required else "denied"
        request_value = {
            "agent": request.agent,
            "requested_action": request.requested_action,
            "target": request.target,
            "target_revision": request.target_revision,
            "evidence": request.evidence,
            "confidence": request.confidence,
        }
        return self.store.create_remediation(
            incident_id, request_value, decision.to_dict(), status
        )

    def run_demo(self) -> dict[str, Any]:
        key = f"demo-{len(self.store.list_incidents()) + 1}"
        events = demo_events(key)
        results = [self.ingest(event) for event in events]
        incident_id = results[0]["incident_id"]
        incident = self.store.get_incident(incident_id)
        assert incident is not None
        top = incident["hypotheses"][0]
        remediation = self.request_remediation(
            incident_id,
            {
                "agent": "remediation-agent",
                "requested_action": "gitops_rollback",
                "target": f"vajrarange/{top['candidate']}",
                "target_revision": "last-known-good",
                "evidence": top["evidence"],
                "confidence": top["score"],
            },
        )
        approved = self.store.approve_remediation(remediation["remediation_id"], "demo-human")
        verified = self.store.verify_remediation(approved["remediation_id"], "verification-agent", True)
        return {
            "incident": self.store.get_incident(incident_id),
            "remediation": verified,
            "message": "Demo completed through policy, approval, GitOps proposal, and verification.",
        }


def demo_events(correlation_key: str) -> list[dict[str, Any]]:
    common = {
        "cluster": "development-cluster",
        "namespace": "vajrarange",
        "attributes": {"correlation_key": correlation_key},
    }
    return [
        {
            **common,
            "timestamp": "2026-08-05T14:03:00Z",
            "service": "ai-recommendation-service",
            "event_type": "runtime.unexpected_process",
            "source": "ebpf-sensor",
            "workload_identity": "spiffe://vajramesh.local/ns/vajrarange/sa/ai-recommendation-service",
        },
        {
            **common,
            "timestamp": "2026-08-05T14:04:00Z",
            "service": "ai-recommendation-service",
            "event_type": "security.secret_access",
            "source": "falco",
        },
        {
            **common,
            "timestamp": "2026-08-05T14:05:00Z",
            "service": "ai-recommendation-service",
            "event_type": "network.suspicious_outbound",
            "source": "hubble",
        },
        {
            **common,
            "timestamp": "2026-08-05T14:07:00Z",
            "service": "postgresql",
            "event_type": "database.latency_high",
            "source": "opentelemetry",
        },
        {
            **common,
            "timestamp": "2026-08-05T14:09:00Z",
            "service": "payment-service",
            "event_type": "slo.breached",
            "source": "prometheus",
        },
    ]
