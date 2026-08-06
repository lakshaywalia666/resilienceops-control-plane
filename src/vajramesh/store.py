from __future__ import annotations

import json
import sqlite3
from functools import wraps
from pathlib import Path
from threading import RLock
from typing import Any

from .models import Event, new_id, utc_now


SCHEMA = """
PRAGMA foreign_keys = ON;
CREATE TABLE IF NOT EXISTS events (
    event_id TEXT PRIMARY KEY,
    timestamp TEXT NOT NULL,
    cluster TEXT NOT NULL,
    namespace TEXT NOT NULL,
    service TEXT NOT NULL,
    event_type TEXT NOT NULL,
    source TEXT NOT NULL,
    payload TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS incidents (
    incident_id TEXT PRIMARY KEY,
    correlation_key TEXT NOT NULL,
    title TEXT NOT NULL,
    severity TEXT NOT NULL,
    status TEXT NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS active_incident_key
ON incidents(correlation_key) WHERE status NOT IN ('verified', 'closed');
CREATE TABLE IF NOT EXISTS incident_events (
    incident_id TEXT NOT NULL REFERENCES incidents(incident_id),
    event_id TEXT NOT NULL REFERENCES events(event_id),
    PRIMARY KEY (incident_id, event_id)
);
CREATE TABLE IF NOT EXISTS hypotheses (
    incident_id TEXT NOT NULL REFERENCES incidents(incident_id),
    rank INTEGER NOT NULL,
    candidate TEXT NOT NULL,
    score REAL NOT NULL,
    evidence TEXT NOT NULL,
    PRIMARY KEY (incident_id, rank)
);
CREATE TABLE IF NOT EXISTS remediations (
    remediation_id TEXT PRIMARY KEY,
    incident_id TEXT NOT NULL REFERENCES incidents(incident_id),
    status TEXT NOT NULL,
    request TEXT NOT NULL,
    decision TEXT NOT NULL,
    gitops_branch TEXT,
    created_at TEXT NOT NULL,
    approved_at TEXT,
    verified_at TEXT
);
CREATE TABLE IF NOT EXISTS audit_records (
    sequence INTEGER PRIMARY KEY AUTOINCREMENT,
    timestamp TEXT NOT NULL,
    actor TEXT NOT NULL,
    action TEXT NOT NULL,
    subject TEXT NOT NULL,
    detail TEXT NOT NULL
);
"""


def synchronized(method: Any) -> Any:
    @wraps(method)
    def wrapper(self: "Store", *args: Any, **kwargs: Any) -> Any:
        with self._lock:
            return method(self, *args, **kwargs)

    return wrapper


class Store:
    def __init__(self, database: str | Path = "data/vajramesh.db") -> None:
        self.database = str(database)
        self._lock = RLock()
        if self.database != ":memory:":
            Path(self.database).parent.mkdir(parents=True, exist_ok=True)
        self.connection = sqlite3.connect(self.database, check_same_thread=False)
        self.connection.row_factory = sqlite3.Row
        self.connection.executescript(SCHEMA)

    def serialized(self) -> RLock:
        return self._lock

    @synchronized
    def close(self) -> None:
        self.connection.close()

    @synchronized
    def backup_to(self, destination: str | Path) -> dict[str, Any]:
        destination_path = Path(destination)
        if destination_path.exists():
            raise FileExistsError(f"backup destination already exists: {destination_path}")
        if self.database != ":memory:" and destination_path.resolve() == Path(self.database).resolve():
            raise ValueError("backup destination must differ from the live database")
        destination_path.parent.mkdir(parents=True, exist_ok=True)
        target = sqlite3.connect(destination_path)
        try:
            self.connection.backup(target)
        finally:
            target.close()
        return self.database_summary(destination_path)

    @staticmethod
    def database_summary(database: str | Path) -> dict[str, Any]:
        path = Path(database)
        if not path.is_file():
            raise FileNotFoundError(f"SQLite database not found: {path}")
        connection = sqlite3.connect(path)
        connection.row_factory = sqlite3.Row
        try:
            integrity = connection.execute("PRAGMA integrity_check").fetchone()[0]
            tables = [
                row["name"]
                for row in connection.execute(
                    "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
                ).fetchall()
            ]
            counts = {
                table: connection.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0]
                for table in tables
            }
            return {"integrity": integrity, "tables": counts}
        finally:
            connection.close()

    @staticmethod
    def verify_restore(backup: str | Path, restore_target: str | Path) -> dict[str, Any]:
        backup_path = Path(backup)
        restore_path = Path(restore_target)
        if not backup_path.is_file():
            raise FileNotFoundError(f"backup not found: {backup_path}")
        if restore_path.exists():
            raise FileExistsError(f"restore target already exists: {restore_path}")
        restore_path.parent.mkdir(parents=True, exist_ok=True)
        source = sqlite3.connect(backup_path)
        target = sqlite3.connect(restore_path)
        try:
            source.backup(target)
        finally:
            target.close()
            source.close()
        backup_summary = Store.database_summary(backup_path)
        restored_summary = Store.database_summary(restore_path)
        if backup_summary["integrity"] != "ok" or restored_summary["integrity"] != "ok":
            raise sqlite3.DatabaseError("SQLite integrity check failed")
        if backup_summary["tables"] != restored_summary["tables"]:
            raise sqlite3.DatabaseError("restored table counts differ from the backup")
        return {"backup": backup_summary, "restored": restored_summary, "equivalent": True}

    @synchronized
    def save_event(self, event: Event) -> bool:
        cursor = self.connection.execute(
            "INSERT OR IGNORE INTO events VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (
                event.event_id,
                event.timestamp,
                event.cluster,
                event.namespace,
                event.service,
                event.event_type,
                event.source,
                json.dumps(event.to_dict(), sort_keys=True),
            ),
        )
        self.connection.commit()
        return cursor.rowcount == 1

    @synchronized
    def incident_for_event(self, event_id: str) -> dict[str, Any] | None:
        row = self.connection.execute(
            """SELECT i.* FROM incidents i
               JOIN incident_events ie ON ie.incident_id = i.incident_id
               WHERE ie.event_id = ? ORDER BY i.created_at LIMIT 1""",
            (event_id,),
        ).fetchone()
        return dict(row) if row else None

    @synchronized
    def find_active_incident(self, correlation_key: str) -> dict[str, Any] | None:
        row = self.connection.execute(
            "SELECT * FROM incidents WHERE correlation_key = ? AND status NOT IN ('verified', 'closed')",
            (correlation_key,),
        ).fetchone()
        return dict(row) if row else None

    @synchronized
    def create_incident(self, correlation_key: str, title: str, severity: str) -> dict[str, Any]:
        now = utc_now()
        incident = {
            "incident_id": new_id("inc"),
            "correlation_key": correlation_key,
            "title": title,
            "severity": severity,
            "status": "investigating",
            "created_at": now,
            "updated_at": now,
        }
        self.connection.execute(
            "INSERT INTO incidents VALUES (:incident_id, :correlation_key, :title, :severity, :status, :created_at, :updated_at)",
            incident,
        )
        self.connection.commit()
        self.audit("system", "incident.created", incident["incident_id"], {"correlation_key": correlation_key})
        return incident

    @synchronized
    def attach_event(self, incident_id: str, event_id: str) -> None:
        self.connection.execute(
            "INSERT OR IGNORE INTO incident_events (incident_id, event_id) VALUES (?, ?)",
            (incident_id, event_id),
        )
        self.connection.execute(
            "UPDATE incidents SET updated_at = ? WHERE incident_id = ?", (utc_now(), incident_id)
        )
        self.connection.commit()

    @synchronized
    def events_for_incident(self, incident_id: str) -> list[dict[str, Any]]:
        rows = self.connection.execute(
            """SELECT e.payload FROM events e JOIN incident_events ie ON e.event_id = ie.event_id
               WHERE ie.incident_id = ? ORDER BY e.timestamp, e.event_id""",
            (incident_id,),
        ).fetchall()
        return [json.loads(row["payload"]) for row in rows]

    @synchronized
    def replace_hypotheses(self, incident_id: str, hypotheses: list[dict[str, Any]]) -> None:
        with self.connection:
            self.connection.execute("DELETE FROM hypotheses WHERE incident_id = ?", (incident_id,))
            for rank, hypothesis in enumerate(hypotheses, start=1):
                self.connection.execute(
                    "INSERT INTO hypotheses VALUES (?, ?, ?, ?, ?)",
                    (
                        incident_id,
                        rank,
                        hypothesis["candidate"],
                        hypothesis["score"],
                        json.dumps(hypothesis["evidence"]),
                    ),
                )

    @synchronized
    def list_incidents(self) -> list[dict[str, Any]]:
        rows = self.connection.execute("SELECT * FROM incidents ORDER BY created_at DESC").fetchall()
        return [dict(row) for row in rows]

    @synchronized
    def get_incident(self, incident_id: str) -> dict[str, Any] | None:
        row = self.connection.execute("SELECT * FROM incidents WHERE incident_id = ?", (incident_id,)).fetchone()
        if not row:
            return None
        result = dict(row)
        result["events"] = self.events_for_incident(incident_id)
        hypotheses = self.connection.execute(
            "SELECT rank, candidate, score, evidence FROM hypotheses WHERE incident_id = ? ORDER BY rank",
            (incident_id,),
        ).fetchall()
        result["hypotheses"] = [
            {**dict(item), "evidence": json.loads(item["evidence"])} for item in hypotheses
        ]
        remediations = self.connection.execute(
            "SELECT * FROM remediations WHERE incident_id = ? ORDER BY created_at", (incident_id,)
        ).fetchall()
        result["remediations"] = [self._decode_remediation(dict(item)) for item in remediations]
        return result

    @synchronized
    def create_remediation(
        self, incident_id: str, request: dict[str, Any], decision: dict[str, Any], status: str
    ) -> dict[str, Any]:
        remediation = {
            "remediation_id": new_id("rem"),
            "incident_id": incident_id,
            "status": status,
            "request": json.dumps(request, sort_keys=True),
            "decision": json.dumps(decision, sort_keys=True),
            "gitops_branch": None,
            "created_at": utc_now(),
            "approved_at": None,
            "verified_at": None,
        }
        self.connection.execute(
            """INSERT INTO remediations
               (remediation_id, incident_id, status, request, decision, gitops_branch, created_at, approved_at, verified_at)
               VALUES (:remediation_id, :incident_id, :status, :request, :decision, :gitops_branch, :created_at, :approved_at, :verified_at)""",
            remediation,
        )
        self.connection.commit()
        self.audit(request["agent"], "remediation.requested", remediation["remediation_id"], decision)
        return self._decode_remediation(remediation)

    @synchronized
    def get_remediation(self, remediation_id: str) -> dict[str, Any] | None:
        row = self.connection.execute(
            "SELECT * FROM remediations WHERE remediation_id = ?", (remediation_id,)
        ).fetchone()
        return self._decode_remediation(dict(row)) if row else None

    @synchronized
    def approve_remediation(self, remediation_id: str, actor: str) -> dict[str, Any]:
        remediation = self.get_remediation(remediation_id)
        if not remediation:
            raise LookupError("remediation not found")
        if remediation["status"] != "awaiting_approval":
            raise ValueError(f"cannot approve remediation in {remediation['status']} state")
        branch = f"remediation/{remediation['incident_id']}/{remediation_id}"
        now = utc_now()
        self.connection.execute(
            "UPDATE remediations SET status = 'gitops_proposed', gitops_branch = ?, approved_at = ? WHERE remediation_id = ?",
            (branch, now, remediation_id),
        )
        self.connection.execute(
            "UPDATE incidents SET status = 'remediating', updated_at = ? WHERE incident_id = ?",
            (now, remediation["incident_id"]),
        )
        self.connection.commit()
        self.audit(actor, "remediation.approved", remediation_id, {"gitops_branch": branch})
        return self.get_remediation(remediation_id)  # type: ignore[return-value]

    @synchronized
    def verify_remediation(self, remediation_id: str, actor: str, recovered: bool) -> dict[str, Any]:
        remediation = self.get_remediation(remediation_id)
        if not remediation:
            raise LookupError("remediation not found")
        if remediation["status"] != "gitops_proposed":
            raise ValueError(f"cannot verify remediation in {remediation['status']} state")
        remediation_status = "verified" if recovered else "verification_failed"
        incident_status = "verified" if recovered else "investigating"
        now = utc_now()
        with self.connection:
            self.connection.execute(
                "UPDATE remediations SET status = ?, verified_at = ? WHERE remediation_id = ?",
                (remediation_status, now, remediation_id),
            )
            self.connection.execute(
                "UPDATE incidents SET status = ?, updated_at = ? WHERE incident_id = ?",
                (incident_status, now, remediation["incident_id"]),
            )
        self.audit(actor, "remediation.verified", remediation_id, {"recovered": recovered})
        return self.get_remediation(remediation_id)  # type: ignore[return-value]

    @synchronized
    def audit(self, actor: str, action: str, subject: str, detail: dict[str, Any]) -> None:
        self.connection.execute(
            "INSERT INTO audit_records (timestamp, actor, action, subject, detail) VALUES (?, ?, ?, ?, ?)",
            (utc_now(), actor, action, subject, json.dumps(detail, sort_keys=True)),
        )
        self.connection.commit()

    @synchronized
    def audit_records(self) -> list[dict[str, Any]]:
        rows = self.connection.execute("SELECT * FROM audit_records ORDER BY sequence").fetchall()
        return [{**dict(row), "detail": json.loads(row["detail"])} for row in rows]

    @staticmethod
    def _decode_remediation(value: dict[str, Any]) -> dict[str, Any]:
        result = dict(value)
        for key in ("request", "decision"):
            if isinstance(result.get(key), str):
                result[key] = json.loads(result[key])
        return result
