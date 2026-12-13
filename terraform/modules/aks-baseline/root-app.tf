# -----------------------------------------------------------------------------
# Az app of apps gyökere: az egyetlen Application, amelyet a Terraform
# közvetlenül a clusterbe tesz. A környezet repójának apps/ könyvtárát figyeli:
# ami ott van, azt létrehozza, ami onnan eltűnik, azt törli (prune).
# -----------------------------------------------------------------------------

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
