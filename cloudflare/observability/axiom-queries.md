# Axiom queries + monitors — Hutatsu Worker abuse dashboard (BE9)

Dataset: `hutatsu-worker` (one event per kept request, schema in
`log.mjs`). Replace the dataset name if the owner creates it under
another name. Plain successful asset serves are sampled
(`sampleRate` on every event, default 0.1); errors, health,
index/release and invalid-scan traffic are never sampled, so abuse
panels below are exact and only the traffic-volume panel needs the
`sampleRate` extrapolation shown.

## Panels (APL)

Requests by route class and status (exact for abuse classes):

```apl
['hutatsu-worker']
| where event == 'worker_request'
| summarize count() by bin(_time, 5m), routeClass, status
```

Estimated total traffic (sample-corrected):

```apl
['hutatsu-worker']
| where event == 'worker_request'
| extend weight = 1.0 / sampleRate
| summarize estimated = sum(weight) by bin(_time, 5m), routeClass
```

Rate-limit pressure (429s — the anti-abuse door doing its job):

```apl
['hutatsu-worker']
| where status == 429
| summarize count() by bin(_time, 5m), routeClass, country
```

Scan / invalid-path probing:

```apl
['hutatsu-worker']
| where routeClass == 'invalid'
| summarize count() by bin(_time, 5m), status, country, asn
```

Extension-index fetches (version adoption + index hammering):

```apl
['hutatsu-worker']
| where routeClass == 'index'
| summarize count() by bin(_time, 1h), key, status
```

Transform fallback rate (Images quota / outage signal):

```apl
['hutatsu-worker']
| where isnotempty(transform)
| summarize total = count(), fallback = countif(transform == 'fallback-original')
    by bin(_time, 1h)
| extend fallbackRate = todouble(fallback) / total
```

Server errors:

```apl
['hutatsu-worker']
| where status >= 500
| summarize count() by bin(_time, 5m), worker, routeClass, status
```

Top repeat offenders (only populated when LOG_IP_SALT is set;
fingerprints are salted HMACs, never raw addresses):

```apl
['hutatsu-worker']
| where isnotempty(ipHash) and status >= 400
| summarize errors = count(), routes = dcount(routeClass)
    by ipHash, country, asn
| sort by errors desc
| take 25
```

Health-endpoint flood:

```apl
['hutatsu-worker']
| where routeClass == 'health'
| summarize count() by bin(_time, 5m), status
```

Log-sink failures (Workers Logs only — these never reach Axiom,
by definition; check Workers Logs / Logpush for this marker):

```text
event == "log_sink_failed"
```

## Monitors to create in Axiom (owner gate: dataset + token first)

Create as threshold monitors on the dataset, notify the owner's
existing alert channel. Suggested starting thresholds — tune after
a week of real traffic, do not treat them as proven baselines:

| Monitor | Condition | Window |
|---|---|---|
| Abuse burst | `status == 429` count > 300 | 5m |
| Scan burst | `routeClass == 'invalid'` count > 500 | 5m |
| Index hammering | `routeClass == 'index'` count > 1000 | 5m |
| Server errors | `status >= 500` count > 20 | 5m |
| Transform fallback | fallbackRate > 0.25 with total > 100 | 1h |
| Health flood | `routeClass == 'health'` count > 300 | 5m |

Grafana alternative: `grafana-dashboard.json` in this directory
imports the same panels against an Axiom datasource. The Grafana
instance host must be registered with the connector (and the
instance un-paused) before anyone can create it live — see
README.md owner gates. The Axiom-native monitors above do not
depend on Grafana.
