# ST2DCE Project - DevOps end-to-end deliverable

## Status

| #  | Requirement                                                                                         | Pts | State                   |
| -- | --------------------------------------------------------------------------------------------------- | --- | ----------------------- |
| R1 | Git and collaboration (branching, reviewed PRs, no secrets)                                         | 2   | Yuhao just finished     |
| R2 | CI/CD (build, tests, lint, security scan, immutable tag, automated deploy)                          | 4   | Yuhao finished in 10/12 |
| R3 | Containerization (multi-stage or minimal base, non-root, pinned, .dockerignore)                     | 1   | Yuhao finished in 12/12 |
| R4 | Kubernetes (Deployment, Service, ConfigMap, Secret, probes, resources, 2+ replicas, rolling update) | 3   | Yuhao finished in 13/12 |
| R5 | [Infrastructure as Code](#r5-preview-environment) | 3 | Local and CI verified |
| R6 | [Observability](#r6-observability) | 3 | Metrics, dashboard, both alerts and centralized logs verified |
| R7 | Incident and postmortem (fault injection, timeline, 5 Whys, runbook, actions)                       | 3   | [Exercise documented](docs/incident-timeline.md) |
| R8 | Documentation (README rebuilds the project from scratch)                                            | 1   | [Guide documented](#rebuild-from-scratch); clean-clone check pending |

## Demo video

[Watch the project demo video (5–8 minutes)](https://drive.google.com/file/d/1v5N8sTCK5iQINfi5dWphwpzVDnQDG3Xa/view?usp=sharing) — covers the CI/CD pipeline run, Kubernetes deployment, Grafana dashboard, alert firing and Loki log query.

## Project overview

This project is a small Express REST API backed by PostgreSQL. It exposes
`/health`, `/ready`, `/items`, and `/metrics`; the API runs as a non-root
container on Kubernetes. Prometheus collects metrics, Grafana displays metrics
and logs, and Alloy forwards structured application logs to Loki. The purpose
is to demonstrate the path from source code through CI/CD and deployment to
monitoring and incident response.

```mermaid
flowchart LR
    U[Client] --> S[API Service]
    S --> A[API Deployment: 2 pods]
    A -->|SQL| P[PostgreSQL Service]
    P --> D[PostgreSQL pod + PVC]
    A -->|/metrics| M[Prometheus]
    M --> G[Grafana dashboard + alerts]
    A -->|JSON stdout logs| L[Alloy]
    L --> K[Loki]
    K --> G
```

## Rebuild from scratch

Use the **PowerShell** commands below from a fresh checkout. The Terraform
workflow creates a disposable local `kind` cluster; the Kubernetes guide is an
alternative for deploying to an existing cluster. Do not use the same cluster
for both paths.

### Prerequisites

- Git
- Docker with Linux containers enabled
- kind 0.27.0
- kubectl with Kustomize support
- Terraform 1.17.2 (the version used by CI)
- Helm 3 (needed for the observability stack)

Clone the repository and enter its root:

```powershell
git clone https://github.com/JackyHuang75414/st2dce-project.git
Set-Location st2dce-project
```

Then follow these sections in order:

1. [Provision the disposable cluster and namespace](#r5-preview-environment).
2. In the same section, build the image, load it into kind, render the dev
   overlay with the local image tag, and wait for both deployments.
3. Use the [R6 observability instructions](#r6-observability) to install
   Prometheus/Grafana and Loki/Alloy, then verify metrics and logs.
4. To remove the environment, follow the **Destroy** commands in R5. Terraform
   deletes the namespace and cluster; this also removes the demo database and
   monitoring data.

The commands and expected checks are detailed below. Never commit Terraform
state, plan files, kubeconfig files, generated credentials, or local secrets.

## Team

| Member (GitHub)                                  | Role                                    |
| ------------------------------------------------ | --------------------------------------- |
| @JackyHuang75414                                 | CI/CD and container                     |
| @Djalli94                                        | Infrastructure and observability        |
| _@_[yinghui-ren](https://github.com/yinghui-ren) | Application, incident and documentation |

## Individual Contribution Statements

### Yuhao Huang — R1–R4 (@JackyHuang75414)

I was responsible for version control and collaboration, CI/CD, containerization and the Kubernetes deployment. I set up the main branch protection rules and the pull-request workflow with required review, added the .gitignore, and built the GitHub Actions pipeline that installs, lints and tests the application, scans dependencies, the repository and the image with Trivy, detects leaked secrets with gitleaks, publishes the image to GHCR tagged with the commit SHA, and deploys it to a kind cluster with a /ready smoke test. I wrote the multi-stage, non-root Dockerfile and the Kustomize base and overlays for the API and PostgreSQL, including readiness and liveness probes, resource requests and limits, and the rolling-update strategy. I also implemented the PostgreSQL connection and the /ready and /items endpoints with their tests.

### Djallil — R5–R6 (@Djalli94)

I was responsible for infrastructure as code and observability. I wrote the Terraform configuration that creates and destroys the disposable kind cluster and the namespace, with variables, validation and outputs, and the Terraform workflow that runs fmt, validate, plan and apply, deploys the application, checks /ready and always destroys the environment. I configured Prometheus metric collection with a ServiceMonitor and two alert rules, HighErrorRate and HighLatency, built the Grafana dashboard for the API's golden signals, and set up centralized logging with Alloy and Loki, including documented queries for errors and slow requests.

### Yinghui Ren — R7–R8 (@yinghui-ren)

I was responsible for the incident exercise and documentation. I ran a controlled fault-injection exercise on the disposable cluster using the /error and /slow endpoints, confirmed that HighErrorRate and HighLatency reached the Firing state, correlated the metrics with logs in Grafana and Loki, and verified recovery through /ready and /items. I wrote the incident timeline, the blameless postmortem and the runbook, and completed the README with the project overview and rebuild-from-scratch instructions.

## GenAI Usage Declaration

The project was designed, implemented and documented by the team. Generative AI coding assistants were used as a debugging and verification aid during development: they helped identify and fix bugs, run and check tests and builds, and review configuration and documentation.

Concrete uses:

- Diagnosing and fixing CI and configuration errors, for example the git history required by the secret scanner, the lowercase GHCR image name, and the Trivy finding in the runtime image.
- Running and verifying checks such as npm lint, npm test, docker build, kubectl kustomize, deployment rollouts and the /ready smoke test, and interpreting the results.
- Reviewing configuration files and documentation for consistency with the project requirements.

All suggested changes were reviewed by the team before being committed and were verified with the test suite (npm test, 5 tests), ESLint, the Docker image build and container check, Kubernetes deployment and rollout checks, and the /ready and /items endpoints against PostgreSQL. The CI pipeline (build, lint, tests, security scans, image build and deployment jobs) validated every change. Monitoring and incident results were obtained from real Prometheus, Grafana and Loki runs recorded in the repository.

No credentials, tokens, kubeconfigs or state files were committed to the repository. The team remains responsible for all submitted content.

The team also used the course material and the official documentation of Kubernetes, Kustomize, Terraform, Prometheus, Grafana, Loki and Alloy as technical references.

R7 materials: [incident timeline](docs/incident-timeline.md), [postmortem](docs/postmortem.md), and [runbook](docs/runbook.md).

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

[Terraform preview #1](https://github.com/JackyHuang75414/st2dce-project/actions/runs/49417799987/job/152109879021)
passed on commit `11e8941` in 1 min 31 s. The API returned `{"status":"ready"}`.
Terraform destroyed both resources and the final check confirmed the cluster was gone.
The [workflow](.github/workflows/terraform.yml) runs on pushes to `main` and
`feature/terraform-observability`, pull requests to `main` and manual dispatch.

In GitHub Actions, open **Terraform preview** for the feature branch.
Check that validation passes, the plan adds two resources and the saved
plan is applied. The runner must use its own cluster named
`st2dce-${{ github.run_id }}-${{ github.run_attempt }}`.
Verify both rollouts, a successful `/ready` response and the destruction
of both resources in the same job. The local cluster stays available for R6.

Keep the local cluster running through R6. Only after the demo, stop the port
forwards and destroy the disposable cluster. This also removes the database and logs.

```powershell
terraform -chdir=infra destroy
kind get clusters
Remove-Item Env:KUBECONFIG, Env:TF_VAR_cluster_name, Env:TF_VAR_namespace
```

Review the destroy plan locally. In CI use an `if: always()` cleanup step
with `destroy -auto-approve` on the same runner. Never commit state, plans
or kubeconfig. See [state ownership](ANSWERS.md#r5-infrastructure-as-code).

## R6 Observability

Install Helm in addition to the R5 prerequisites. Use the same preview for
all steps. In each new PowerShell terminal at the repository root, run
`$env:KUBECONFIG = (Resolve-Path infra/kubeconfig -ErrorAction Stop).Path`.
Keep each port forward running in a separate terminal. Install logging before
generating demo traffic so the logs cover the entire test.

```mermaid
flowchart TD
    S[API Service] --> A[Two API pods]
    A --> DB[PostgreSQL]
    P[Prometheus] -->|Scrape /metrics| A
    P -->|Alerts| M[Alertmanager]
    A -->|JSON logs| C[Alloy]
    C --> L[Loki]
    G[Grafana] -->|PromQL| P
    G -->|LogQL| L
```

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

### Install monitoring

Use the chart version tested locally. Run from the repository root in PowerShell.

```powershell
$env:KUBECONFIG = (Resolve-Path infra/kubeconfig -ErrorAction Stop).Path
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo update prometheus-community
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack --version 96.2.1 -n monitoring --create-namespace --wait --timeout 10m
kubectl apply -f monitoring/prometheus/service-monitor.yaml
kubectl -n monitoring get pods
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
```

In [Prometheus](http://localhost:9090/query), run
`up{namespace="dev",service="app"}`. Expect one series per API pod, both
equal to 1. This checks metric collection. Use `/ready` to check database access.

### Grafana dashboard

Load the versioned dashboard from another terminal.

```powershell
$env:KUBECONFIG = (Resolve-Path infra/kubeconfig -ErrorAction Stop).Path
kubectl -n monitoring create configmap st2dce-api-dashboard --from-file=monitoring/grafana/dashboard.json --dry-run=client -o yaml |
  kubectl label --local -f - grafana_dashboard=1 -o yaml |
  kubectl apply -f -
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
```

Open [ST2DCE - API Overview](http://localhost:3000/d/st2dce-api).
Use the admin credentials from the `monitoring-grafana` Secret locally.
To retrieve the password in a private terminal, run the following command.
Keep its output out of recordings and commits.

```powershell
$encoded = kubectl -n monitoring get secret monitoring-grafana -o jsonpath="{.data.admin-password}"
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded))
```

Generate requests to `/items` for at least two scrape intervals to populate
the rate and latency panels. See [metric definitions](ANSWERS.md#r6-observability).

### Alert test procedure

Run `kubectl apply -f monitoring/prometheus/alerts.yaml` on the preview cluster.
Both rules reached Firing during the local test. To verify the last hour
in Prometheus, run the following query and expect two series with value 1.

```promql
max_over_time(ALERTS{namespace="dev",alertname=~"HighLatency|HighErrorRate",alertstate="firing"}[1h])
```

Check [Prometheus Alerts](http://localhost:9090/alerts) for `HighErrorRate`
and `HighLatency`. Keep the API port forward on 8080 open.

```powershell
$until = (Get-Date).AddMinutes(4)
while ((Get-Date) -lt $until) {
    curl.exe -sS -o NUL -w "error HTTP %{http_code}\n" http://localhost:8080/error
    curl.exe -sS -o NUL -w "slow %{time_total}s\n" http://localhost:8080/slow
}
```

Both rules use a five-minute window. Each condition must remain true for
two minutes to move from Pending to Firing. Capture the firing state for
the demo. Stop synthetic errors and send normal traffic to `/items` until
the window clears and the rules return to Inactive.

### Centralized logs

The preview uses a single pod with Alloy and Loki. Alloy reads logs for
`app=app` in dev through the Kubernetes API. Grafana discovers Loki through
the datasource ConfigMap. Storage is temporary and logs are lost if the
logging pod is deleted. This setup is intended for local demos.

Apply the [logging manifest](monitoring/logging/stack.yaml) from the repository root with the preview kubeconfig.

```powershell
kubectl apply -f monitoring/logging/stack.yaml
kubectl -n monitoring rollout status deployment/st2dce-logs --timeout=240s
kubectl -n monitoring logs deployment/st2dce-logs -c alloy --tail=20
```

In [Grafana Explore](http://localhost:3000/explore), open the data source menu next to Outline, select Loki, switch to Code and choose the last 15 minutes. Start with
`{namespace="dev", app="app"}` and check for both pod labels. The readiness
probes generate logs even without manual requests. Repeat the synthetic
test after installation to find errors and slow requests with these queries.

```logql
{namespace="dev", app="app"} | json | status >= 500 | __error__=""
```

```logql
{namespace="dev", app="app"} | json | duration_ms > 1000 | __error__=""
```

For the demo, run the [alert test](#alert-test-procedure) after Loki is ready.
Show the traffic, a firing alert and matching log entries. Select the last hour
if the test ended more than 15 minutes ago. After stopping the simulation,
verify that both rules return to Inactive and that `/ready` succeeds.
