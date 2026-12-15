# Runbook

These procedures target the local `kind` setup documented in the project README. They assume `kubectl` is pointed at the intended disposable cluster. Confirm the current context before making changes, and never print Secret contents into terminals or recordings.

```sh
kubectl config current-context
kubectl get pods,svc -n dev
```

## Scenario 1: API 5xx rate or latency alert

### Diagnose

1. Check Prometheus or Grafana for `HighErrorRate` / `HighLatency`; note the alert start time and affected labels.
2. Check both app replicas and recent events:

   ```sh
   kubectl get pods -n dev -l app=app -o wide
   kubectl describe deployment/app -n dev
   kubectl get events -n dev --sort-by=.lastTimestamp
   ```

3. Inspect recent structured request logs and correlate the route, status, and duration with the alert window:

   ```sh
   kubectl logs -n dev -l app=app --since=15m --prefix
   ```

   In Grafana Explore, use `{namespace="dev", app="app"} | json | status >= 500 | __error__=""` for errors, or `{namespace="dev", app="app"} | json | duration_ms > 1000 | __error__=""` for slow requests.
4. Check whether traffic is intentionally targeting `/error` or `/slow`. These routes are fault-injection helpers; distinguish a planned drill from unexpected API failures.

### Mitigate

- For an approved drill, stop the request generator and record who stopped it and when.
- For unexpected errors, stop the source of abnormal traffic if identified, preserve a short log sample, and keep healthy replicas running. Do not restart all replicas before collecting evidence.
- If a recent application rollout aligns with the alert and errors persist, roll back to the last known-good image only after confirming the deployment and image revision:

  ```sh
  kubectl rollout history deployment/app -n dev
  kubectl rollout undo deployment/app -n dev
  kubectl rollout status deployment/app -n dev --timeout=180s
  ```

### Verify and close

```sh
kubectl get pods -n dev -l app=app
kubectl rollout status deployment/app -n dev --timeout=180s
kubectl port-forward -n dev svc/app 8080:80
```

In another terminal, confirm `/ready` succeeds and normal `/items` requests work. Confirm the alert returns to Inactive after its evaluation window, then record the recovery time and link the relevant dashboard/log evidence.

## Scenario 2: PostgreSQL unavailable or API not ready

### Diagnose

1. Check API readiness, PostgreSQL pod state, PVC binding, and recent events:

   ```sh
   kubectl get pods,svc,pvc -n dev
   kubectl describe deployment/postgres -n dev
   kubectl describe pvc/postgres-data -n dev
   kubectl get events -n dev --sort-by=.lastTimestamp
   ```

2. Check PostgreSQL logs and API logs. Avoid printing the `app-secret` object because it contains the database connection string:

   ```sh
   kubectl logs -n dev deployment/postgres --since=15m
   kubectl logs -n dev deployment/app --since=15m
   ```

3. Check that the `postgres` Service has endpoints and the database pod is Ready:

   ```sh
   kubectl get endpoints postgres -n dev
   kubectl exec -n dev deployment/postgres -- pg_isready -U app -d app
   ```

### Mitigate

- If PostgreSQL is restarting, use pod events and logs to identify the cause before restarting it again.
- If the PVC is not Bound, inspect the claim and cluster storage provisioner. Do not delete the PVC or database pod volume as a first response; that can destroy lab data.
- If the PostgreSQL deployment is unavailable because of a recent change, restore the last known-good manifest/image and wait for the database pod to become Ready.
- The API returns 503 when database operations fail. Keep the API deployment available while restoring PostgreSQL; readiness should remain the signal that the dependency is still unavailable.

### Verify and close

```sh
kubectl rollout status deployment/postgres -n dev --timeout=180s
kubectl rollout status deployment/app -n dev --timeout=180s
kubectl get endpoints postgres -n dev
```

Confirm `/ready` returns `{"status":"ready"}` and a normal `/items` request succeeds. Check that 503 logs stop and readiness probes remain healthy before declaring all-clear. Record the cause, recovery time, and any data checks performed.

## Incident record checklist

For every real incident or controlled drill, record the environment, fault or symptom, start/end timestamps with timezone, detection source, impact, mitigation, verification, all-clear, and evidence links. Label a planned fault-injection exercise as a drill; do not describe it as an unplanned production incident.
