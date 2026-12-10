# Kubernetes deployment (R4)

Two components run in the cluster: the API (`app`) and its database (`postgres`).

```
k8s/
├── namespaces.yaml              dev, staging
├── base/                        what every environment shares
│   ├── app-deployment.yaml      2 replicas, probes, resources, non-root
│   ├── app-service.yaml         ClusterIP 80 -> 3000
│   ├── postgres-deployment.yaml 1 replica + PVC, pg_isready probes
│   ├── postgres-service.yaml    ClusterIP 5432
│   ├── postgres-pvc.yaml        1Gi
│   └── kustomization.yaml       ConfigMap (APP_ENV, PORT) + Secret (DATABASE_URL)
└── overlays/
    ├── dev/                     namespace dev, 2 replicas, APP_ENV=dev
    └── staging/                 namespace staging, 3 replicas, APP_ENV=staging
```

## What the manifests provide

| Requirement | Where |
|---|---|
| Deployment, Service | `app-deployment.yaml`, `app-service.yaml` |
| ConfigMap, Secret | `kustomization.yaml` (generators, so the values are per environment) |
| Liveness / readiness probes | `/health` (process alive) and `/ready` (database reachable) |
| Resource requests and limits | both Deployments |
| At least 2 replicas | `replicas: 2` in the base, overridden per overlay |
| Rolling update | `maxSurge: 1`, `maxUnavailable: 0` |
| Traceability | the image tag is the commit SHA, set by the pipeline |

## Deploy locally

```bash
kind create cluster --name st2dce
kubectl apply -f k8s/namespaces.yaml

docker build -t ghcr.io/jackyhuang75414/st2dce-project:$(git rev-parse HEAD) .
kind load docker-image ghcr.io/jackyhuang75414/st2dce-project:$(git rev-parse HEAD) --name st2dce

cd k8s/overlays/dev
kustomize edit set image ghcr.io/jackyhuang75414/st2dce-project=ghcr.io/jackyhuang75414/st2dce-project:$(git rev-parse HEAD)
cd -

kubectl apply -k k8s/overlays/dev
kubectl rollout status deployment/app -n dev
kubectl rollout status deployment/postgres -n dev

kubectl port-forward -n dev svc/app 8080:80
curl http://localhost:8080/health
curl http://localhost:8080/ready
curl -X POST http://localhost:8080/items -H "Content-Type: application/json" -d '{"name":"first item"}'
curl http://localhost:8080/items
```

## Update and roll back

```bash
kubectl rollout status deployment/app -n dev
kubectl rollout history deployment/app -n dev
kubectl rollout undo deployment/app -n dev
```

## Destroy

```bash
kubectl delete -k k8s/overlays/dev
kind delete cluster --name st2dce
```

## Extension to a hybrid or multi-cloud setup

Nothing in `base/` is specific to `kind` or to a cloud: the image comes from a registry,
the configuration comes from the ConfigMap and the Secret, and the differences between
targets live in the overlays. On a cloud provider the `Service` becomes a
`LoadBalancer` (or an Ingress with a managed controller), the PVC uses the managed
storage class instead of the local one, and the cluster is created by the cloud
Terraform provider instead of `kind`; the application manifests do not change. Each
target keeps its own overlay and its own Terraform state, so an on-prem cluster and a
cloud cluster can run the same code with different infrastructure, and GitOps
(Argo CD / Flux) can pull the overlay that matches each cluster.
