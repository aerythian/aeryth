# Telemetry connector

One connector speaks **OTLP/HTTP Protobuf**. Point it at an OpenTelemetry Collector,
Grafana Alloy, Datadog Agent, or another OTLP-compatible endpoint.

```
LLM traffic                 Aeryth                         Existing tools
-----------        ----------------------             -----------------
proxy ────────>   usage_events (Postgres) ────────>  OTLP Collector
                       │  same transaction                  │
                       v                                   ├─ Grafana
                 telemetry_deliveries                       ├─ Datadog
                       │                                   └─ any OTLP backend
                       v
                 retrying worker
```

## What is sent

```
OTLP logs (one record / request)       OTLP metrics (dashboard-friendly)
───────────────────────────────       ─────────────────────────────────
provider · model · token usage         aeryth.ai.requests
cost · CO₂ · latency                   aeryth.ai.tokens
policy status · risk level              aeryth.ai.cost
pseudonymous user reference             aeryth.ai.co2
NO prompt / response content            aeryth.ai.latency
                                        aeryth.ai.policy_violations
```

Standard GenAI fields use `gen_ai.*`; Aeryth-specific fields use `aeryth.*`.
The database remains the source of truth. OTLP metrics are for dashboards and alerts.

## Configure

```
POST /api/connectors
Authorization: Bearer <admin JWT>

{
  "name": "Company Collector",
  "type": "otlp_http",
  "endpoint": "https://otel.company.example/otlp",
  "headers": { "Authorization": "Bearer <token>" },
  "signals": ["logs", "metrics"]
}
```

Headers are encrypted at rest and are never returned by the API. Test the endpoint:

```
POST /api/connectors/<connector-id>/test
GET  /api/connectors/<connector-id>/health
```

The connector appends the standard signal paths:

```
configured base: https://collector.example/otlp
logs:            https://collector.example/otlp/v1/logs
metrics:         https://collector.example/otlp/v1/metrics
```

## Local Collector fixture

Use the fixture below to inspect real OTLP Protobuf payloads:

```yaml
receivers:
  otlp:
    protocols:
      http:
        endpoint: 0.0.0.0:4318
exporters:
  debug:
    verbosity: detailed
service:
  pipelines:
    logs:
      receivers: [otlp]
      exporters: [debug]
    metrics:
      receivers: [otlp]
      exporters: [debug]
```

```
docker run --rm -p 4318:4318 \
  -v "$PWD/aeryth-back/test/telemetry/otel-collector.yaml:/etc/otelcol/config.yaml:ro" \
  otel/opentelemetry-collector
```

Then set the connector endpoint to `http://host.docker.internal:4318` in development.

## Delivery behavior

```
usage saved + delivery jobs saved
              │
              v
        worker claims batch
              │
       ┌──────┴──────┐
       v             v
   OTLP 2xx       timeout / 429 / 5xx
       │             │
   delivered     exponential retry
                         │
                    8 failures
                         │
                        dead
```

Customer endpoint failures never block LLM traffic or analytics ingestion. Production
connectors require HTTPS and reject private-network destinations to prevent SSRF.
