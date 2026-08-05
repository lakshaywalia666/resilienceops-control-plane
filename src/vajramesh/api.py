from __future__ import annotations

import json
import re
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

from .service import VajraMeshService


def openapi_document() -> dict[str, Any]:
    return {
        "openapi": "3.1.0",
        "info": {"title": "VajraMesh M0 API", "version": "0.1.0"},
        "paths": {
            "/health": {"get": {"summary": "Health check"}},
            "/api/v1/events": {"post": {"summary": "Ingest a canonical event"}},
            "/api/v1/incidents": {"get": {"summary": "List incidents"}},
            "/api/v1/incidents/{incident_id}": {"get": {"summary": "Get incident evidence"}},
            "/api/v1/incidents/{incident_id}/remediations": {
                "post": {"summary": "Submit a policy-gated action request"}
            },
            "/api/v1/remediations/{remediation_id}/approve": {
                "post": {"summary": "Approve and create a GitOps proposal"}
            },
            "/api/v1/remediations/{remediation_id}/verify": {
                "post": {"summary": "Record recovery verification"}
            },
            "/api/v1/demo": {"post": {"summary": "Run the complete local demonstration"}},
        },
    }


def make_handler(service: VajraMeshService) -> type[BaseHTTPRequestHandler]:
    class Handler(BaseHTTPRequestHandler):
        server_version = "VajraMesh/0.1"

        def log_message(self, format: str, *args: Any) -> None:
            print(f"{self.address_string()} - {format % args}")

        def _send(self, status: int, payload: dict[str, Any] | list[Any]) -> None:
            body = json.dumps(payload, indent=2).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(body)

        def _body(self) -> dict[str, Any]:
            length = int(self.headers.get("Content-Length", "0"))
            if length > 1_000_000:
                raise ValueError("request body exceeds 1 MB")
            raw = self.rfile.read(length)
            value = json.loads(raw or b"{}")
            if not isinstance(value, dict):
                raise ValueError("request body must be a JSON object")
            return value

        def do_GET(self) -> None:  # noqa: N802
            if self.path == "/health":
                self._send(HTTPStatus.OK, {"status": "ok", "service": "vajramesh"})
                return
            if self.path == "/openapi.json":
                self._send(HTTPStatus.OK, openapi_document())
                return
            if self.path == "/api/v1/incidents":
                self._send(HTTPStatus.OK, {"items": service.store.list_incidents()})
                return
            match = re.fullmatch(r"/api/v1/incidents/([^/]+)", self.path)
            if match:
                incident = service.store.get_incident(match.group(1))
                if not incident:
                    self._send(HTTPStatus.NOT_FOUND, {"error": "incident not found"})
                else:
                    self._send(HTTPStatus.OK, incident)
                return
            if self.path == "/api/v1/audit":
                self._send(HTTPStatus.OK, {"items": service.store.audit_records()})
                return
            self._send(HTTPStatus.NOT_FOUND, {"error": "route not found"})

        def do_POST(self) -> None:  # noqa: N802
            try:
                if self.path == "/api/v1/events":
                    self._send(HTTPStatus.CREATED, service.ingest(self._body()))
                    return
                if self.path == "/api/v1/demo":
                    self._send(HTTPStatus.CREATED, service.run_demo())
                    return
                match = re.fullmatch(r"/api/v1/incidents/([^/]+)/remediations", self.path)
                if match:
                    self._send(
                        HTTPStatus.CREATED,
                        service.request_remediation(match.group(1), self._body()),
                    )
                    return
                match = re.fullmatch(r"/api/v1/remediations/([^/]+)/approve", self.path)
                if match:
                    body = self._body()
                    actor = str(body.get("actor", "human-approver"))
                    self._send(HTTPStatus.OK, service.store.approve_remediation(match.group(1), actor))
                    return
                match = re.fullmatch(r"/api/v1/remediations/([^/]+)/verify", self.path)
                if match:
                    body = self._body()
                    actor = str(body.get("actor", "verification-agent"))
                    recovered = body.get("recovered")
                    if not isinstance(recovered, bool):
                        raise ValueError("recovered must be a boolean")
                    self._send(
                        HTTPStatus.OK,
                        service.store.verify_remediation(match.group(1), actor, recovered),
                    )
                    return
                self._send(HTTPStatus.NOT_FOUND, {"error": "route not found"})
            except json.JSONDecodeError:
                self._send(HTTPStatus.BAD_REQUEST, {"error": "invalid JSON"})
            except LookupError as exc:
                self._send(HTTPStatus.NOT_FOUND, {"error": str(exc)})
            except (ValueError, TypeError) as exc:
                self._send(HTTPStatus.BAD_REQUEST, {"error": str(exc)})

    return Handler


def serve(service: VajraMeshService, host: str, port: int) -> None:
    server = ThreadingHTTPServer((host, port), make_handler(service))
    print(f"VajraMesh listening on http://{host}:{port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
