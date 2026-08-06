from __future__ import annotations

import unittest

from vajramesh.service import VajraMeshService
from vajramesh.store import Store


OBSERVED_AT = "2026-08-06T08:00:00Z"


def topology_observation() -> dict:
    nodes = [
        {
            "node_id": "cluster:gateway-lab",
            "kind": "cluster",
            "name": "gateway-lab",
            "observed_at": OBSERVED_AT,
        },
        {
            "node_id": "datastore:vajrarange:postgresql",
            "kind": "datastore",
            "name": "postgresql",
            "cluster": "gateway-lab",
            "namespace": "vajrarange",
            "observed_at": OBSERVED_AT,
        },
        {
            "node_id": "service:vajrarange:payment-service",
            "kind": "service",
            "name": "payment-service",
            "cluster": "gateway-lab",
            "namespace": "vajrarange",
            "observed_at": OBSERVED_AT,
            "attributes": {"journey": "checkout"},
        },
        {
            "node_id": "journey:checkout",
            "kind": "customer_journey",
            "name": "checkout",
            "observed_at": OBSERVED_AT,
        },
    ]
    edges = [
        {
            "source": "service:vajrarange:payment-service",
            "target": "datastore:vajrarange:postgresql",
            "relationship": "depends_on",
            "impact_direction": "target_to_source",
            "observed_at": OBSERVED_AT,
        },
        {
            "source": "journey:checkout",
            "target": "service:vajrarange:payment-service",
            "relationship": "depends_on",
            "impact_direction": "target_to_source",
            "observed_at": OBSERVED_AT,
        },
        {
            "source": "service:vajrarange:payment-service",
            "target": "cluster:gateway-lab",
            "relationship": "deployed_to",
            "impact_direction": "target_to_source",
            "observed_at": OBSERVED_AT,
        },
    ]
    return {"nodes": nodes, "edges": edges}


class DigitalTwinTest(unittest.TestCase):
    def setUp(self) -> None:
        self.store = Store(":memory:")
        self.service = VajraMeshService(self.store)

    def tearDown(self) -> None:
        self.store.close()

    def test_topology_ingestion_is_persisted_and_idempotent(self) -> None:
        first = self.service.ingest_topology(topology_observation())
        second = self.service.ingest_topology(topology_observation())
        graph = self.store.topology()

        self.assertEqual(
            {"received": 4, "created": 4, "updated": 0, "unchanged": 0, "stale": 0},
            first["nodes"],
        )
        self.assertEqual(
            {"received": 3, "created": 3, "updated": 0, "unchanged": 0, "stale": 0},
            first["edges"],
        )
        self.assertEqual(
            {"received": 4, "created": 0, "updated": 0, "unchanged": 4, "stale": 0},
            second["nodes"],
        )
        self.assertEqual(
            {"received": 3, "created": 0, "updated": 0, "unchanged": 3, "stale": 0},
            second["edges"],
        )
        self.assertEqual(4, len(graph["nodes"]))
        self.assertEqual(3, len(graph["edges"]))
        self.assertTrue(all(edge["edge_id"].startswith("edge_") for edge in graph["edges"]))
        self.assertEqual(
            ["topology.observed", "topology.observed"],
            [record["action"] for record in self.store.audit_records()],
        )

    def test_blast_radius_is_directional_cycle_safe_and_depth_bounded(self) -> None:
        self.service.ingest_topology(topology_observation())

        database = self.service.blast_radius("datastore:vajrarange:postgresql")
        self.assertEqual(2, database["affected_count"])
        self.assertEqual({"customer_journey": 1, "service": 1}, database["affected_by_kind"])
        self.assertEqual(
            [
                "datastore:vajrarange:postgresql",
                "service:vajrarange:payment-service",
                "journey:checkout",
            ],
            database["affected"][1]["path"],
        )

        cluster = self.service.blast_radius("cluster:gateway-lab", max_depth=1)
        self.assertEqual(1, cluster["affected_count"])
        self.assertEqual("service:vajrarange:payment-service", cluster["affected"][0]["node"]["node_id"])
        self.assertEqual(0, self.service.blast_radius("journey:checkout")["affected_count"])

    def test_unknown_edge_endpoint_rolls_back_the_whole_observation(self) -> None:
        invalid = topology_observation()
        invalid["edges"][0]["target"] = "datastore:missing"
        with self.assertRaisesRegex(ValueError, "unknown nodes: datastore:missing"):
            self.service.ingest_topology(invalid)
        self.assertEqual({"nodes": [], "edges": []}, self.store.topology())
        self.assertEqual([], self.store.audit_records())

    def test_stale_observation_cannot_overwrite_newer_topology(self) -> None:
        current = topology_observation()
        current["nodes"][2]["attributes"] = {"version": "current"}
        self.service.ingest_topology(current)
        stale = topology_observation()
        stale["nodes"] = [dict(stale["nodes"][2])]
        stale["nodes"][0]["observed_at"] = "2026-08-06T07:59:00Z"
        stale["nodes"][0]["attributes"] = {"version": "stale"}
        stale["edges"] = []

        result = self.service.ingest_topology(stale)
        control_plane = next(
            node
            for node in self.store.topology()["nodes"]
            if node["node_id"] == "service:vajrarange:payment-service"
        )
        self.assertEqual(1, result["nodes"]["stale"])
        self.assertEqual({"version": "current"}, control_plane["attributes"])

    def test_invalid_direction_depth_and_unknown_node_fail_closed(self) -> None:
        invalid = topology_observation()
        invalid["edges"][0]["impact_direction"] = "guess"
        with self.assertRaisesRegex(ValueError, "impact_direction"):
            self.service.ingest_topology(invalid)
        with self.assertRaisesRegex(ValueError, "max_depth"):
            self.service.blast_radius("cluster:gateway-lab", max_depth=9)
        with self.assertRaisesRegex(LookupError, "not found"):
            self.service.blast_radius("cluster:missing")


if __name__ == "__main__":
    unittest.main()
