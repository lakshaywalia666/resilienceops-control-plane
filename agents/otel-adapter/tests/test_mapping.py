from __future__ import annotations

import unittest

from opentelemetry.proto.common.v1.common_pb2 import AnyValue, KeyValue
from opentelemetry.proto.metrics.v1.metrics_pb2 import Metric
from opentelemetry.proto.trace.v1.trace_pb2 import Span

from otel_adapter.mapping import metric_event, span_event


def attribute(key: str, value: str | int) -> KeyValue:
    if isinstance(value, int):
        return KeyValue(key=key, value=AnyValue(int_value=value))
    return KeyValue(key=key, value=AnyValue(string_value=value))


class MappingTest(unittest.TestCase):
    resource = {"service.name": "payment-service", "k8s.namespace.name": "vajrarange"}

    def test_span_becomes_trace_correlated_event(self) -> None:
        span = Span(
            name="deployment.changed",
            trace_id=bytes.fromhex("12" * 16),
            span_id=bytes.fromhex("34" * 8),
            start_time_unix_nano=1_700_000_000_000_000_000,
            end_time_unix_nano=1_700_000_000_010_000_000,
            attributes=[
                attribute("vajramesh.event_type", "deployment.changed"),
                attribute("code.commit", "d821fe9"),
            ],
        )
        event = span_event(self.resource, span)
        assert event is not None
        self.assertEqual("opentelemetry-collector", event["source"])
        self.assertEqual("12" * 16, event["trace_id"])
        self.assertEqual(10.0, event["attributes"]["duration_ms"])
        self.assertTrue(event["event_id"].startswith("evt_otel_"))

    def test_histogram_point_becomes_slo_event(self) -> None:
        metric = Metric(name="checkout.duration", unit="ms")
        point = metric.histogram.data_points.add(
            start_time_unix_nano=1_700_000_000_000_000_000,
            time_unix_nano=1_700_000_001_000_000_000,
            count=1,
            sum=360,
            min=360,
            max=360,
        )
        point.attributes.extend(
            [
                attribute("vajramesh.event_type", "slo.breached"),
                attribute("vajramesh.correlation_key", "ab" * 16),
                attribute("evidence.threshold_ms", 250),
            ]
        )
        event = metric_event(self.resource, metric, point)
        assert event is not None
        self.assertEqual("slo.breached", event["event_type"])
        self.assertEqual(360, event["attributes"]["max"])
        self.assertEqual(250, event["attributes"]["evidence.threshold_ms"])


if __name__ == "__main__":
    unittest.main()
