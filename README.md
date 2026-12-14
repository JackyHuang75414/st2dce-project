# ST2DCE Project - DevOps end-to-end deliverable

## Status

| #  | Requirement                                                                                         | Pts | State                   |
| -- | --------------------------------------------------------------------------------------------------- | --- | ----------------------- |
| R1 | Git and collaboration (branching, reviewed PRs, no secrets)                                         | 2   | Yuhao just finished     |
| R2 | CI/CD (build, tests, lint, security scan, immutable tag, automated deploy)                          | 4   | Yuhao finished in 10/12 |
| R3 | Containerization (multi-stage or minimal base, non-root, pinned, .dockerignore)                     | 1   | Yuhao finished in 12/12 |
| R4 | Kubernetes (Deployment, Service, ConfigMap, Secret, probes, resources, 2+ replicas, rolling update) | 3   | Yuhao finished in 13/12 |
| R5 | [Infrastructure as Code](#r5-preview-environment) | 3 | Local deployment verified, CI pending |
| R6 | [Observability](#r6-observability) | 3 | API instrumented |
| R7 | Incident and postmortem (fault injection, timeline, 5 Whys, runbook, actions)                       | 3   |                         |
| R8 | Documentation (README rebuilds the project from scratch)                                            | 1   |                         |

## Team

| Member (GitHub)                                  | Role                                    |
| ------------------------------------------------ | --------------------------------------- |
| @JackyHuang75414                                 | CI/CD and container                     |
| @Djalli94                                        | Infrastructure and observability        |
| _@_[yinghui-ren](https://github.com/yinghui-ren) | Application, incident and documentation |

Individual contribution statements are submitted separately.

## R5 Preview environment

Terraform creates a dedicated kind cluster and the dev namespace.
The [Kubernetes guide](k8s/README.md) describes the alternative manual setup.
Use only one setup per cluster.

Prerequisites are Git, Docker with Linux containers, kind, kubectl with
built-in Kustomize and Terraform 1.4+. Run from the repository root in PowerShell.
Use a unique cluster name and a dedicated kubeconfig so the preview cannot
replace the current lab context.

```powershell
$env:TF_VAR_cluster_name = "st2dce-preview"
$env:TF_VAR_namespace = "dev"
$env:KUBECONFIG = Join-Path (Get-Location) "infra/kubeconfig"
terraform -chdir=infra fmt -check
terraform -chdir=infra init
terraform -chdir=infra validate
terraform -chdir=infra plan "-out=preview.tfplan"
terraform -chdir=infra apply "preview.tfplan"
terraform -chdir=infra output
terraform -chdir=infra state list
kubectl get nodes
kubectl get namespace dev
```

The local run produced a Ready control plane and an Active dev namespace.
To deploy the current commit, build the image and substitute its tag in the
rendered dev overlay in memory. Keep the tracked manifests unchanged.

```powershell
& {
    $env:KUBECONFIG = (Resolve-Path infra/kubeconfig -ErrorAction Stop).Path
    if ((kubectl config current-context) -ne "kind-st2dce-preview") { throw "Unexpected cluster" }
    $image = "st2dce-app:$(git rev-parse HEAD)"
    $base = "ghcr.io/jackyhuang75414/st2dce-project:0.1.0"
    $yaml = kubectl kustomize k8s/overlays/dev
    if ($LASTEXITCODE -ne 0 -or !($yaml -like "*$base*")) { throw "Check the dev overlay image" }
    docker build -t $image .
    if ($LASTEXITCODE) { throw "Build failed" }
    kind load docker-image $image --name st2dce-preview
    if ($LASTEXITCODE) { throw "Image load failed" }
    $yaml.Replace($base, $image) | kubectl apply -f -
    if ($LASTEXITCODE) { throw "Deployment failed" }
    foreach ($name in "postgres", "app") {
        kubectl -n dev rollout status deployment/$name --timeout=180s
        if ($LASTEXITCODE) { throw "Check deployment $name" }
    }
    kubectl -n dev get pods,svc,pvc
}
```

Use the [API checks](#r6-observability) before cleanup.

The local test passed with two ready API pods, one ready PostgreSQL pod
and a bound 1 GiB volume. The API readiness check succeeded through port 8080.

### CI preview acceptance checks

In GitHub Actions, open **Terraform preview** for the feature branch.
Check that validation passes, the plan adds two resources and the saved
plan is applied. The runner must use its own cluster named
`st2dce-${{ github.run_id }}-${{ github.run_attempt }}`.
Verify both rollouts, a successful `/ready` response and the destruction
of both resources in the same job. The local cluster stays available for R6.

After testing, destroy only the disposable cluster. Its database is disposable too.

```powershell
terraform -chdir=infra destroy
kind get clusters
Remove-Item Env:KUBECONFIG, Env:TF_VAR_cluster_name, Env:TF_VAR_namespace
```

Review the destroy plan locally. In CI use an `if: always()` cleanup step
with `destroy -auto-approve` on the same runner. Never commit state, plans
or kubeconfig. See [state ownership](ANSWERS.md#r5-infrastructure-as-code).

## R6 Observability

The API already exports Prometheus metrics and writes JSON request logs.
With the API running in dev, open a separate terminal for port forwarding
using the same kubeconfig as the deployment.

```powershell
kubectl -n dev port-forward svc/app 8080:80
```

In a second terminal, generate a request before looking for HTTP series.

```powershell
Invoke-RestMethod http://localhost:8080/ready
Invoke-RestMethod http://localhost:8080/items
(Invoke-WebRequest http://localhost:8080/metrics).Content -split "`n" |
  Select-String '^http_requests_total|^http_request_duration_seconds_bucket'
kubectl -n dev logs -l app=app --tail=10
```

The monitoring stack is planned. Use Helm to install kube-prometheus-stack
as release `monitoring` in namespace `monitoring`. Configure a ServiceMonitor
with label `release: monitoring`, namespace selector `dev`, service selector
`app: app`, port `http` and path `/metrics`. Verify two healthy API targets.
Provision the dashboard and alert rules described in [ANSWERS.md](ANSWERS.md#r6-observability).

Configure Grafana Alloy to collect API stdout from both pods and forward
it to Loki with stream labels `namespace`, `app` and `pod`. Add Loki as a
Grafana data source. In Explore, select Loki and try these LogQL queries.

```logql
{namespace="dev", app="app"} | json | status >= 500 | __error__=""
```

```logql
{namespace="dev", app="app"} | json | duration_ms > 1000 | __error__=""
```

For the demo, send repeated requests to `/error` and `/slow` in the preview
for several minutes. Show the traffic, a firing alert and matching log entries.
Stop the test traffic and verify recovery with successful requests.
