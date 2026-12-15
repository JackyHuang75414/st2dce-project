# Postmortem: API error-rate alert exercise

## Summary

This was a planned fault-injection exercise in the disposable `dev` environment, not a production outage. On 2026-12-15, repeated requests to the application's `/error` route produced HTTP 500 responses; `/slow` requests exceeded one second. Prometheus showed `HighErrorRate` and `HighLatency` in Firing, with a 16.2% 5xx ratio and P95 latency of 1.808 seconds. Loki returned route-filtered JSON records for both behaviors. At 17:10:45 +01:00, `/ready` and `/items` returned HTTP 200 and the instant query for firing project alerts was empty.

The exercise demonstrated detection and recovery. It also exposed a containment gap: the fault-injection routes are part of the same API deployment and are not documented as restricted to a demo environment. The exact start/end times for the traffic loop and exact alert transition times were not captured, so this report records only observed log/check times and does not infer a precise incident duration.

## Impact

- **Environment:** disposable `dev` cluster only, according to the exercise record.
- **User impact:** none reported; test traffic intentionally generated the errors and delays.
- **Data impact:** none reported.
- **Duration:** the traffic generator ran for approximately four minutes. Exact alert firing and recovery transition times were not retained; the final all-clear check was at 17:10:45 +01:00.

## Detection and response

Prometheus showed `HighErrorRate` and `HighLatency` Firing during the run, with values of 0.162 for the 5xx ratio and 1.808 seconds for P95 latency. The team correlated the exercise with Grafana metrics and JSON logs in Loki. After the traffic loop ended, `/ready` and `/items` returned HTTP 200; the current alert query returned no firing project alerts.

See [incident timeline](incident-timeline.md) for the event sequence and [runbook](runbook.md) for repeatable triage steps.

## Root cause (5 Whys)

1. **Why did the 5xx alert fire?** Repeated requests produced enough HTTP 500 responses to exceed the configured error-rate threshold.
2. **Why did those requests return 500?** The `/error` route intentionally returns HTTP 500 for about 30% of calls to support fault-injection exercises.
3. **Why could the exercise generate sustained errors through the application Service?** The route is included in the normal API deployment and reachable like the other routes.
4. **Why was the route not isolated from ordinary deployments?** The application does not currently enforce a demo-only mode or an access restriction for fault-injection endpoints.
5. **Why is there no deployment guard?** The lab prioritized reusable demo endpoints, while environment-specific exposure controls were not included in the delivery checklist.

The root cause of this exercise was the deliberate use of an unguarded fault-injection route, not an accidental software defect. The response also relies on an operator stopping the generator; future demos should make the scope and cleanup step explicit.

## What went well

- The app exposes request metrics and structured JSON logs that can be correlated by route and status.
- The two symptom-based alerts fired during the recorded exercise.
- The test generator could be stopped without a rollback or data repair.
- Readiness and alert recovery were checked after mitigation.

## What needs improvement

- Restrict fault-injection routes to explicitly enabled non-production environments.
- Preserve timestamped alert and recovery evidence for the final demonstration.
- Document the owner and stop condition for synthetic traffic before starting a drill.

## Action items

| Action | Owner | Due date | Completion evidence |
|---|---|---|---|
| Add an environment guard so `/error` and `/slow` are available only when an explicit demo setting is enabled; cover both enabled and disabled behavior. | Application owner (Yinghui Ren) | 2026-12-18 | Change merged; normal deployment returns 404 for demo routes and the disposable demo deployment can still run the drill. |
| Add a drill checklist that records start/end timestamps, alert transitions, and the final readiness check. | Incident/documentation owner (Yinghui Ren) | 2026-12-17 | Checklist used in a timestamped rehearsal; evidence linked from the incident timeline. |
| Repeat the controlled drill after route gating and retain dashboard, alert, and Loki evidence in the demo materials. | Observability owner (Djallil Ahamada) | 2026-12-20 | Both alerts fire and return to Inactive; matching logs and successful `/ready` are recorded. |

These are proposed follow-up items for the team to accept and track; the repository does not yet contain proof that they are complete.
