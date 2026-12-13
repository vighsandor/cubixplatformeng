# -----------------------------------------------------------------------------
# Demóalkalmazás (colors) – a "fejlesztőcsapat" alkalmazása, nem a platformé
#
# Nem része az aks-baseline-nak: a környezet Argo CD-repójába külön fájlként
# kerül (apps/colors.yaml), a product projektbe, ahogy egy fejlesztőcsapat is
# tenné. A namespace-ét a platform adja (product_namespaces).
# Füstteszt: Ingress -> External DNS -> DNS-rekord -> Traefik -> TLS -> Pod.
# -----------------------------------------------------------------------------

variable "demo_app_enabled" {
  description = "Települjön-e a colors demóalkalmazás."
  type        = bool
  default     = true
}

variable "demo_app_color" {
  description = "A colors demóalkalmazás színe (a konténerkép tagje): blue, red, green, yellow, orange, purple. Üresen a chart alapértelmezése."
  type        = string
  default     = ""

  validation {
    condition     = contains(["", "blue", "red", "green", "yellow", "orange", "purple"], var.demo_app_color)
    error_message = "A demo_app_color értéke: blue, red, green, yellow, orange vagy purple (vagy üres)."
  }
}

locals {
  colors_application = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name        = "colors"
      namespace   = module.argocd.release.namespace
      finalizers  = ["resources-finalizer.argocd.argoproj.io"]
      annotations = { "argocd.argoproj.io/sync-wave" = "0" }
    }
    spec = {
      project = "product"
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = "colors"
      }
      source = {
        repoURL        = "oci://docker.io/ecklm/colors-demo-app"
        targetRevision = "1.0.0"
        path           = "."
        helm = {
          valuesObject = merge(
            {
              ingress = {
                host        = "colors.${module.dns.zone.name}"
                annotations = { "cert-manager.io/cluster-issuer" = "letsencrypt" }
              }
            },
            var.demo_app_color != "" ? { image = { tag = var.demo_app_color } } : {},
          )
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

resource "github_repository_file" "colors" {
  count = var.demo_app_enabled ? 1 : 0

  repository          = module.aks_baseline.repository.name
  branch              = "main"
  file                = "${module.aks_baseline.apps_dir}/colors.yaml"
  content             = yamlencode(local.colors_application)
  commit_message      = "colors: Argo CD Application (${local.resource_basename})"
  overwrite_on_create = true
}
