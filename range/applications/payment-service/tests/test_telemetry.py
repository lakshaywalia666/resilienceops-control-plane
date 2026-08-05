from __future__ import annotations

import unittest

from payment_service.telemetry import incident_metric_attributes


class TelemetryAttributeTest(unittest.TestCase):
    def test_metric_attributes_preserve_trace_and_evidence(self) -> None:
        values = incident_metric_attributes(
            "ab" * 16, "slo.breached", threshold_ms=250, observed_ms=351.5
        )

        self.assertEqual("ab" * 16, values["vajramesh.correlation_key"])
        self.assertEqual("slo.breached", values["vajramesh.event_type"])
        self.assertEqual(250, values["evidence.threshold_ms"])
        self.assertEqual(351.5, values["evidence.observed_ms"])


if __name__ == "__main__":
    unittest.main()
