from __future__ import annotations

import json
import threading
import unittest
from http.server import ThreadingHTTPServer
from urllib.request import Request, urlopen

from vajramesh.api import make_handler
from vajramesh.service import VajraMeshService
from vajramesh.store import Store


class ApiTest(unittest.TestCase):
    def setUp(self) -> None:
        self.store = Store(":memory:")
        self.service = VajraMeshService(self.store)
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.service))
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.base_url = f"http://127.0.0.1:{self.server.server_port}"

    def tearDown(self) -> None:
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=2)
        self.store.close()

    def get(self, path: str) -> dict:
        with urlopen(f"{self.base_url}{path}", timeout=2) as response:
            return json.load(response)

    def post(self, path: str, body: dict | None = None) -> dict:
        request = Request(
            f"{self.base_url}{path}",
            data=json.dumps(body or {}).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urlopen(request, timeout=2) as response:
            return json.load(response)

    def test_health_and_complete_demo(self) -> None:
        self.assertEqual("ok", self.get("/health")["status"])
        self.assertEqual("0.3.1", self.get("/openapi.json")["info"]["version"])
        demo = self.post("/api/v1/demo")
        incident = self.get(f"/api/v1/incidents/{demo['incident']['incident_id']}")

        self.assertEqual("verified", incident["status"])
        self.assertEqual("ai-recommendation-service", incident["hypotheses"][0]["candidate"])
        self.assertEqual("verified", demo["remediation"]["status"])
        self.assertEqual(4, len(self.get("/api/v1/audit")["items"]))


if __name__ == "__main__":
    unittest.main()
