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

##
