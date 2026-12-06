# -----------------------------------------------------------------------------
# aks-baseline: a platform Kubernetesen belüli része, GitOps módon
#
#   Terraform ──> cluster-root-app (Helm, az egyetlen közvetlen Application)
#                   └─ figyeli: <projekt>-<env>-argocd-resources / apps/
#                        ├─ aks-baseline.yaml  (Terraform írja; a platform)
#                        │    └─ aks-baseline Helm chart (charts/aks-baseline)
#                        │         ├─ AppProject: platform, product
#                        │         ├─ Namespace: a product-namespace-ek
#                        │         └─ Application: traefik, cert-manager
#                        │            (+ ClusterIssuer), external-dns
#                        └─ <alkalmazás>.yaml  (a fejlesztőcsapatok)
#
# A platformkomponensek leírása már nem a Terraformban van, hanem a chartban:
# a Terraform csak a környezetfüggő bemenetet (values) adja át.
# -----------------------------------------------------------------------------

resource "github_repository" "argocd_resources" {
  name        = "${var.resource_basename}-argocd-resources"
  description = "Argo CD leírók – ${var.resource_basename} (apps/aks-baseline.yaml: a Terraform kezeli)"
  visibility  = "public" # titok nincs benne; az Argo CD hitelesítés nélkül olvassa
  auto_init   = true     # legyen main ág és első commit, mielőtt a fájlokat írjuk

  has_issues   = false
  has_projects = false
  has_wiki     = false
}

# --- A platform: az aks-baseline Application ----------------------------------------

locals {
  aks_baseline_application = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name       = "aks-baseline"
      namespace  = var.argocd_namespace
      finalizers = ["resources-finalizer.argocd.argoproj.io"]
      # Előbb a platform (projektek, namespace-ek), utána a fejlesztők alkalmazásai
      annotations = { "argocd.argoproj.io/sync-wave" = "-1" }
    }
    spec = {
      # A default projektben van: a platform és a product projektet ő maga hozza létre
      project = "default"
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = var.argocd_namespace
      }
      source = {
        repoURL        = var.chart_repo_url
        targetRevision = var.chart_revision
        path           = var.chart_path
        helm = {
          releaseName  = "aks-baseline"
          valuesObject = var.values
        }
      }
      syncPolicy = {
        automated = { enabled = true, prune = true, selfHeal = true }
        retry = {
          limit   = 10
          backoff = { duration = "15s", factor = 2, maxDuration = "5m" }
        }
      }
    }
  }
}

resource "github_repository_file" "aks_baseline" {
  repository          = github_repository.argocd_resources.name
  branch              = "main"
  file                = "${var.apps_dir}/aks-baseline.yaml"
  content             = yamlencode(local.aks_baseline_application)
  commit_message      = "Terraform: aks-baseline ${var.chart_revision} (${var.resource_basename})"
  overwrite_on_create = true
}

# --- Az app of apps gyökere ---------------------------------------------------------
# Az egyetlen Application, amelyet a Terraform közvetlenül a clusterbe tesz. A
# környezet repójának apps/ könyvtárát figyeli: ami ott van, azt létrehozza,
# ami onnan eltűnik, azt törli (prune).
resource "helm_release" "root_app" {
  name       = "cluster-root-app"
  repository = "https://bedag.github.io/helm-charts"
  chart      = "raw"
  version    = "2.0.2"
  namespace  = var.argocd_namespace

  atomic          = true
  cleanup_on_fail = true

  values = [yamlencode({
    resources = [{
      apiVersion = "argoproj.io/v1alpha1"
      kind       = "Application"
      metadata = {
        name       = "cluster-root-app"
        namespace  = var.argocd_namespace
        finalizers = ["resources-finalizer.argocd.argoproj.io"]
      }
      spec = {
        project = "default"
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = var.argocd_namespace
        }
        source = {
          repoURL        = github_repository.argocd_resources.http_clone_url
          targetRevision = "HEAD"
          path           = var.apps_dir
        }
        syncPolicy = {
          automated = { enabled = true, prune = true, selfHeal = true }
          retry = {
            limit   = 10
            backoff = { duration = "15s", factor = 2, maxDuration = "5m" }
          }
        }
      }
    }]
  })]

  # A repóban már ott van a platform leírója, mire a gyökér elindul
  depends_on = [github_repository_file.aks_baseline]
}
