# Argo CD erőforrás-repó – sbx környezet

Repó: <https://github.com/vighsandor/project-x-sbx-argocd-resources> (ág: `main`, utolsó commit: `801fc71`)

Készült: 2026-11-29 17:22 CET, `scripts/argocd-repo-export.sh sbx`. A repót a Terraform írja
(`terraform/argocd-repo.tf`), az Argo CD gyökér-alkalmazása (`cluster-root-app`) az `apps/` könyvtárát követi.

## Történet

```text
801fc71  2026-11-29 17:14  vighsandor  Terraform: colors (project-x-sbx)

 apps/colors.yaml | 2 --
 1 file changed, 2 deletions(-)
36cd9dc  2026-11-29 16:58  vighsandor  Terraform: colors (project-x-sbx)

 apps/colors.yaml | 2 ++
 1 file changed, 2 insertions(+)
ea0aeee  2026-11-29 16:23  vighsandor  Terraform: project-platform (project-x-sbx)

 apps/project-platform.yaml | 26 ++++++++++++++++++++++++++
 1 file changed, 26 insertions(+)
fcf3866  2026-11-29 16:23  vighsandor  Terraform: traefik (project-x-sbx)

 apps/traefik.yaml | 46 ++++++++++++++++++++++++++++++++++++++++++++++
 1 file changed, 46 insertions(+)
11ab002  2026-11-29 16:23  vighsandor  Terraform: cert-manager (project-x-sbx)

 apps/cert-manager.yaml | 45 +++++++++++++++++++++++++++++++++++++++++++++
 1 file changed, 45 insertions(+)
ba0ba60  2026-11-29 16:23  vighsandor  Terraform: cluster-issuer (project-x-sbx)

 apps/cluster-issuer.yaml | 49 ++++++++++++++++++++++++++++++++++++++++++++++++
 1 file changed, 49 insertions(+)
22069e5  2026-11-29 16:23  vighsandor  Terraform: colors (project-x-sbx)

 apps/colors.yaml | 37 +++++++++++++++++++++++++++++++++++++
 1 file changed, 37 insertions(+)
dfe4c95  2026-11-29 16:23  vighsandor  Terraform: product-namespaces (project-x-sbx)

 apps/product-namespaces.yaml | 43 +++++++++++++++++++++++++++++++++++++++++++
 1 file changed, 43 insertions(+)
efba87d  2026-11-29 16:22  vighsandor  Terraform: project-product (project-x-sbx)

 apps/project-product.yaml | 33 +++++++++++++++++++++++++++++++++
 1 file changed, 33 insertions(+)
a775bd9  2026-11-29 16:22  vighsandor  Terraform: external-dns (project-x-sbx)

 apps/external-dns.yaml | 58 ++++++++++++++++++++++++++++++++++++++++++++++++++
 1 file changed, 58 insertions(+)
799deaf  2026-11-29 16:21  vighsandor  Initial commit

 README.md | 2 ++
 1 file changed, 2 insertions(+)
```

## Fájlok

```text
README.md
apps/cert-manager.yaml
apps/cluster-issuer.yaml
apps/colors.yaml
apps/external-dns.yaml
apps/product-namespaces.yaml
apps/project-platform.yaml
apps/project-product.yaml
apps/traefik.yaml
```

### `README.md`

```markdown
# project-x-sbx-argocd-resources
Argo CD leírók – project-x-sbx (a Terraform kezeli, kézzel ne módosítsd)
```

### `apps/cert-manager.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "Application"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-wave": "0"
  "finalizers":
  - "resources-finalizer.argocd.argoproj.io"
  "name": "cert-manager"
  "namespace": "argocd"
"spec":
  "destination":
    "namespace": "cert-manager"
    "server": "https://kubernetes.default.svc"
  "ignoreDifferences":
  - "group": "admissionregistration.k8s.io"
    "jsonPointers":
    - "/webhooks/0/namespaceSelector/matchExpressions"
    "kind": "ValidatingWebhookConfiguration"
    "name": "cert-manager-webhook"
  "project": "platform"
  "source":
    "chart": "cert-manager"
    "helm":
      "valuesObject":
        "crds":
          "enabled": true
        "prometheus":
          "enabled": false
    "repoURL": "https://charts.jetstack.io"
    "targetRevision": "v1.19.4"
  "syncPolicy":
    "automated":
      "enabled": true
      "prune": true
      "selfHeal": true
    "retry":
      "backoff":
        "duration": "15s"
        "factor": 2
        "maxDuration": "5m"
      "limit": 10
    "syncOptions":
    - "CreateNamespace=true"
    - "ServerSideApply=true"
    - "RespectIgnoreDifferences=true"
```

### `apps/cluster-issuer.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "Application"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-wave": "0"
  "finalizers":
  - "resources-finalizer.argocd.argoproj.io"
  "name": "cluster-issuer"
  "namespace": "argocd"
"spec":
  "destination":
    "namespace": "cert-manager"
    "server": "https://kubernetes.default.svc"
  "ignoreDifferences": []
  "project": "platform"
  "source":
    "chart": "raw"
    "helm":
      "valuesObject":
        "resources":
        - "apiVersion": "cert-manager.io/v1"
          "kind": "ClusterIssuer"
          "metadata":
            "name": "letsencrypt"
          "spec":
            "acme":
              "email": "platformengineer@vighsandor.hu"
              "privateKeySecretRef":
                "name": "letsencrypt-account-key"
              "server": "https://acme-staging-v02.api.letsencrypt.org/directory"
              "solvers":
              - "http01":
                  "ingress": {}
    "repoURL": "https://bedag.github.io/helm-charts"
    "targetRevision": "2.0.2"
  "syncPolicy":
    "automated":
      "enabled": true
      "prune": true
      "selfHeal": true
    "retry":
      "backoff":
        "duration": "15s"
        "factor": 2
        "maxDuration": "5m"
      "limit": 10
    "syncOptions":
    - "CreateNamespace=true"
    - "SkipDryRunOnMissingResource=true"
```

### `apps/colors.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "Application"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-wave": "0"
  "finalizers":
  - "resources-finalizer.argocd.argoproj.io"
  "name": "colors"
  "namespace": "argocd"
"spec":
  "destination":
    "namespace": "colors"
    "server": "https://kubernetes.default.svc"
  "ignoreDifferences": []
  "project": "product"
  "source":
    "helm":
      "valuesObject":
        "ingress":
          "annotations":
            "cert-manager.io/cluster-issuer": "letsencrypt"
          "host": "colors.project-x.sbx.vighsandor.az.cubix-pe.hu"
    "path": "."
    "repoURL": "oci://docker.io/ecklm/colors-demo-app"
    "targetRevision": "1.0.0"
  "syncPolicy":
    "automated":
      "enabled": true
      "prune": true
      "selfHeal": true
    "retry":
      "backoff":
        "duration": "15s"
        "factor": 2
        "maxDuration": "5m"
      "limit": 10
    "syncOptions": []
```

### `apps/external-dns.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "Application"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-wave": "0"
  "finalizers":
  - "resources-finalizer.argocd.argoproj.io"
  "name": "external-dns"
  "namespace": "argocd"
"spec":
  "destination":
    "namespace": "external-dns"
    "server": "https://kubernetes.default.svc"
  "ignoreDifferences": []
  "project": "platform"
  "source":
    "chart": "external-dns"
    "helm":
      "valuesObject":
        "domainFilters":
        - "project-x.sbx.vighsandor.az.cubix-pe.hu"
        "extraArgs":
        - "--azure-resource-group=project-x-sbx-dns"
        "logFormat": "text"
        "podLabels":
          "azure.workload.identity/use": "true"
        "policy": "sync"
        "provider":
          "name": "azure"
        "registry": "txt"
        "secretConfiguration":
          "data":
            "azure.json": "{\"resourceGroup\":\"project-x-sbx-aks\",\"subscriptionId\":\"a6d917d9-aa3b-4f2e-bdbc-d249a8fb8449\",\"useWorkloadIdentityExtension\":true}"
          "enabled": true
          "mountPath": "/etc/kubernetes"
        "serviceAccount":
          "annotations":
            "azure.workload.identity/client-id": "6e1a30dc-f459-4205-b3d5-38eb7e23cd83"
          "name": "external-dns"
        "sources":
        - "ingress"
        "triggerLoopOnEvent": true
        "txtOwnerId": "project-x-sbx-vighsandor-az-cubix-pe-hu"
    "repoURL": "https://kubernetes-sigs.github.io/external-dns/"
    "targetRevision": "1.20.0"
  "syncPolicy":
    "automated":
      "enabled": true
      "prune": true
      "selfHeal": true
    "retry":
      "backoff":
        "duration": "15s"
        "factor": 2
        "maxDuration": "5m"
      "limit": 10
    "syncOptions":
    - "CreateNamespace=true"
```

### `apps/product-namespaces.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "Application"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-wave": "-1"
  "finalizers":
  - "resources-finalizer.argocd.argoproj.io"
  "name": "product-namespaces"
  "namespace": "argocd"
"spec":
  "destination":
    "namespace": "kube-system"
    "server": "https://kubernetes.default.svc"
  "ignoreDifferences": []
  "project": "platform"
  "source":
    "chart": "raw"
    "helm":
      "valuesObject":
        "resources":
        - "apiVersion": "v1"
          "kind": "Namespace"
          "metadata":
            "annotations":
              "argocd.argoproj.io/sync-options": "Delete=false"
            "labels":
              "platform.project-x/product": "true"
            "name": "colors"
    "repoURL": "https://bedag.github.io/helm-charts"
    "targetRevision": "2.0.2"
  "syncPolicy":
    "automated":
      "enabled": true
      "prune": true
      "selfHeal": true
    "retry":
      "backoff":
        "duration": "15s"
        "factor": 2
        "maxDuration": "5m"
      "limit": 10
    "syncOptions":
    - "CreateNamespace=true"
```

### `apps/project-platform.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "AppProject"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-options": "Prune=false"
    "argocd.argoproj.io/sync-wave": "-2"
  "name": "platform"
  "namespace": "argocd"
"spec":
  "clusterResourceWhitelist":
  - "group": "*"
    "kind": "*"
  "description": "Platformkomponensek: ingress, DNS, tanúsítványok, namespace-ek (project-x-sbx)"
  "destinations":
  - "namespace": "kube-system"
    "server": "https://kubernetes.default.svc"
  - "namespace": "ingress-controller"
    "server": "https://kubernetes.default.svc"
  - "namespace": "external-dns"
    "server": "https://kubernetes.default.svc"
  - "namespace": "cert-manager"
    "server": "https://kubernetes.default.svc"
  - "namespace": "colors"
    "server": "https://kubernetes.default.svc"
  "sourceRepos":
  - "*"
```

### `apps/project-product.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "AppProject"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-options": "Prune=false"
    "argocd.argoproj.io/sync-wave": "-2"
  "name": "product"
  "namespace": "argocd"
"spec":
  "description": "A fejlesztők alkalmazásai (project-x-sbx)"
  "destinations":
  - "namespace": "!argocd"
    "server": "https://kubernetes.default.svc"
  - "namespace": "!kube-system"
    "server": "https://kubernetes.default.svc"
  - "namespace": "!ingress-controller"
    "server": "https://kubernetes.default.svc"
  - "namespace": "!external-dns"
    "server": "https://kubernetes.default.svc"
  - "namespace": "!cert-manager"
    "server": "https://kubernetes.default.svc"
  - "namespace": "*"
    "server": "https://kubernetes.default.svc"
  "roles":
  - "description": "Fejlesztők: a product projekt alkalmazásainak teljes kezelése"
    "groups":
    - "662ef25b-6c15-4339-9a22-7e7d532158c0"
    "name": "developer"
    "policies":
    - "p, proj:product:developer, applications, *, product/*, allow"
    - "p, proj:product:developer, logs, get, product/*, allow"
  "sourceRepos":
  - "*"
```

### `apps/traefik.yaml`

```yaml
"apiVersion": "argoproj.io/v1alpha1"
"kind": "Application"
"metadata":
  "annotations":
    "argocd.argoproj.io/sync-wave": "0"
  "finalizers":
  - "resources-finalizer.argocd.argoproj.io"
  "name": "traefik"
  "namespace": "argocd"
"spec":
  "destination":
    "namespace": "ingress-controller"
    "server": "https://kubernetes.default.svc"
  "ignoreDifferences": []
  "project": "platform"
  "source":
    "chart": "traefik"
    "helm":
      "valuesObject":
        "ports":
          "web":
            "http":
              "redirections":
                "entryPoint":
                  "permanent": true
                  "scheme": "https"
                  "to": "websecure"
        "service":
          "annotations":
            "service.beta.kubernetes.io/azure-load-balancer-health-probe-request-path": "/healthz"
    "repoURL": "https://traefik.github.io/charts"
    "targetRevision": "41.2.0"
  "syncPolicy":
    "automated":
      "enabled": true
      "prune": true
      "selfHeal": true
    "retry":
      "backoff":
        "duration": "15s"
        "factor": 2
        "maxDuration": "5m"
      "limit": 10
    "syncOptions":
    - "CreateNamespace=true"
    - "ServerSideApply=true"
```
