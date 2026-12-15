# Report

> Yuhao HUANG, Djallil AHAMADA, Yinghui REN

## 2 The Application

### A REST API with a database:

```
Users → Service app（port 80） → Pod app（container 3000，run app/app.js）
                                          DATABASE_URL
                                Service postgres（5432） → Pod postgres
```

A Node.js + Express REST API—exposing `/health`, `/ready`, `/items`, and `/metrics` endpoints and persisting data in PostgreSQL—is packaged as a container image and pushed to GHCR, tagged with the commit SHA. It is then deployed to Kubernetes via Kustomize as an application Deployment with two replicas.

## R1 - Version Control and Collaboration

| **object**                        | **functions**                                                                                                   |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| GitHub **ruleset** `protect-main` | `main` can only being changed by PR；request **1 person to approve**；cannot force push、cannot delete branch      |
| `.gitignore`                      | tell git「which file do not need to go into repo」：`node_modules/`、`.env`（password）、`*.tfstate`（Terraform status） |
| **Marge process**                 | one person one branch（`YUHAO`、`YUHAO-k8s`）→ PR → other team member Approve → merge                              |

## R2 - CI/CD pipeline

| **Job**      | **what we did**                                                             | **why**                                                                                                        |
| ------------ | --------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| `build-test` | `npm ci` → `npm run lint` → `npm test`                                      | use lockfile install, see logs                                                                                 |
| `security`   | **Trivy**+ **gitleaks**                                                     | if there are any CRITICAL bug or leaked secret, the pipeline will turn red                                     |
| `image`      | `docker build`  ->Trivy                                                     | make sure the image is safe；`needs: build-test` means if there are any error in test, the image will not build |
| `publish`    | login GHCR，publish the image，**tag use commit SHA**                         | every commit refer to an image，can roll back                                                                   |
| `deploy`     | build kind → load → `kubectl apply -k` → wait rollout → smoke test `/ready` | auto deploy                                                                                                    |

## R3 - Containerization

### Docker file:

```
FROM node:20-alpine AS deps 
RUN npm ci --omit=dev 
FROM node:20-alpine AS runtime
COPY --from=deps /app/node_modules ./node_modules
COPY app/app.js app/server.js app/db.js ./
USER node 
CMD ["node", "server.js"]
```

We use the alpine because the entire version is 1gb, but the alpine is only 50mb. And we devide this into 2 part - the build tools (eslint/supertest etc.) do not package into the final image. Then we choose to copy the package.json, the origion code comes after, which we don't need to reinstall dependencies when modifying only the code. Finally, delete npm, we don't need it during running time. 

## R4 - Kubernetes deployment

```
k8s/base/ Shared Environment
 app-deployment.yaml
 app-service.yaml                  #ClusterIP 80 → 3000
 postgres-deployment.yaml          #1 replica + PVC
 postgres-service.yaml             #ClusterIP 5432
 postgres-pvc.yaml 
 kustomization.yaml                #ConfigMap（APP_ENV）+ Secret（DATABASE_URL）
k8s/overlays/dev/
k8s/overlays/staging/ 
```

We use a "base + overlay" approach because the three environments are 95% identical. If we were to maintain three separate copies of the YAML files, a single change—such as updating a probe—would have to be applied in three places, creating a risk of missing one. With overlays, we only define the differences; this makes it immediately obvious during code review exactly how a specific environment differs from the others.

## R5 Infrastructure as Code

**Local provisioning.** Terraform manages the lifetime of a dedicated kind
cluster and its application namespace. The inputs are `cluster_name` and
`namespace`. The outputs are the cluster name, Kubernetes context and
namespace. A separate cluster lets each run reuse the dev overlay without
sharing the PostgreSQL volume or changing another run's resources.

The two `terraform_data` resources run kind and kubectl through `local-exec`.
The namespace depends on the cluster output, so Terraform creates the cluster
first and removes the namespace first on destroy. The local apply added both
resources in 33 seconds. Kubernetes reported a Ready node and an Active dev
namespace. A second plan reported no changes. These resources track inputs
and execution state, so manual deletion outside Terraform requires a separate
check with kind and kubectl.

**Deployment verification.** The dev overlay started two API replicas and
one PostgreSQL pod. All three reported 1/1 Ready with zero restarts at the
time of the check. The 1 GiB claim `postgres-data` was Bound. A successful
request to `/ready` through the API Service confirmed that the application
could reach PostgreSQL. The port forward targets one pod, so we used the
deployment rollout status to verify both replicas.

**CI verification.** [Run #1](https://github.com/JackyHuang75414/st2dce-project/actions/runs/49417799987/job/152109879021)
validated the configuration, applied the saved plan and deployed the commit-tagged
image. After the readiness check passed, Terraform destroyed the namespace
and cluster. A separate check used `kind get clusters` to confirm removal.
Cleanup runs even after a failed test if Terraform initialization succeeded.

The local backend stores state in `infra/`. Each hosted runner owns one state file
from plan through destruction. The job must apply the saved plan and destroy
the environment before the runner exits. A new job cannot recover that local
state. Locally, keep the state until destruction succeeds and use one checkout
per concurrent preview. For shared infrastructure use a remote backend with
locking and restricted access. The repository ignores state, plans, kubeconfig
and provider caches. Commit the provider lock file if generated.

## R6 Observability

**Existing instrumentation.** The API counts completed requests by method,
route and status. Its duration histogram records seconds by method and route.
The middleware skips scrapes and emits JSON logs with status and duration in
milliseconds. Requests to health and readiness endpoints are excluded below
so regular probe traffic cannot mask user-facing failures.

**Metric collection.** The ServiceMonitor in the monitoring namespace selects
the dev Service by `app: app` and scrapes `/metrics` on port `http` every 15 seconds.
Both pod targets returned `up = 1`. The dashboard queries use the Prometheus
data source with UID `prometheus`. The healthy target count is `sum(up{namespace="dev",service="app"})`.
The memory panel uses `process_resident_memory_bytes{namespace="dev",service="app"}`
per pod. All five queries returned series during local testing.

**Dashboard verification.** Grafana loaded the five panels from the
`st2dce-api-dashboard` ConfigMap. A local sample showed two healthy targets,
zero 5xx responses as a fraction of traffic, and a P95 estimate of 47.5 ms.
This estimate interpolates within histogram buckets. The two memory series
represent separate API pods.

**Alert verification.** The simulated traffic triggered both rules.
Prometheus returned `ALERTS` with `alertstate="firing"` and value 1 for
`HighErrorRate` (critical) and `HighLatency` (warning) in dev. This verifies
rule evaluation. External notification delivery was not tested.

**Alert design.** Scope queries to the dev API Service.
Apply rate before aggregation so pod restarts are handled independently.

Requests per second by route

```promql
sum by (route) (rate(http_requests_total{namespace="dev",service="app",route!~"/health|/ready"}[5m]))
```

HTTP 5xx fraction. Alert when this exceeds 0.05 for two minutes.
The fallback supplies zero when traffic exists but no 5xx series exists.

```promql
(
  sum(rate(http_requests_total{namespace="dev",service="app",route!~"/health|/ready",status=~"5.."}[5m]))
  or vector(0)
)
/
sum(rate(http_requests_total{namespace="dev",service="app",route!~"/health|/ready"}[5m]))
```

95th percentile latency in seconds. Alert when this exceeds one second
for two minutes. Keep the bucket boundary label when aggregating both pods.

```promql
histogram_quantile(0.95,
  sum by (le) (rate(http_request_duration_seconds_bucket{namespace="dev",service="app",route!~"/health|/ready"}[5m]))
)
```

**Service level objective (SLO).** Over a rolling seven days, at least 99% of completed
requests to `/items` should return a non-5xx status. The error budget is
1% of those requests. Use the following ratio with a target of 0.99.

```promql
(
  sum(increase(http_requests_total{namespace="dev",service="app",route="/items",status!~"5.."}[7d]))
  or vector(0)
)
/
sum(increase(http_requests_total{namespace="dev",service="app",route="/items"}[7d]))
```

No traffic means no measurement. A short preview cannot establish seven days
of compliance. The synthetic routes exercise both alerts without counting
toward the items SLO. Use the [LogQL examples](README.md#r6-observability)
to identify affected pods and routes during the alert window.

**Centralized logs and recovery.** Alloy collected JSON logs from both dev
API pods and forwarded them to Loki. In Grafana Explore, the one-hour test
window contained 68 HTTP 5xx entries and 107 requests over 1,000 ms.
Replaying the two LogQL filters directly against Loki returned the same counts.
These counts depend on the time range and the random behavior of the test routes.
One slow request returned HTTP 200 after 1,981 ms, illustrating why latency
needs a separate alert from server errors. Both rules later returned to
Inactive with healthy evaluations. The preview uses ephemeral log storage.
