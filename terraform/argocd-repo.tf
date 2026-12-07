# -----------------------------------------------------------------------------
# Az Argo CD erőforrás-repója (GitOps, app of apps)
#
# Környezetenként egy GitHub-repó: <projekt>-<env>-argocd-resources. A
# Terraform ide írja (commitolja) az Argo CD leíróit; a clusterben csak a
# gyökér-alkalmazás van közvetlenül (argocd.tf), minden mást az Argo CD a
# repóból vesz. Így minden változás egy commit a repóban: visszakövethető,
# és egy revert-tel visszaállítható.
#
#   apps/project-platform.yaml      AppProject: platform
#   apps/project-product.yaml       AppProject: product (fejlesztői szerepkörrel)
#   apps/product-namespaces.yaml    Application: a product-alkalmazások namespace-ei
#   apps/<alkalmazás>.yaml          Application: traefik, external-dns, cert-manager,
#                                   cluster-issuer, colors
#
# A repó nyilvános: titok nincs benne (a Helm-értékek is csak azonosítókat
# tartalmaznak), és így az Argo CD hitelesítés nélkül olvashatja.
# -----------------------------------------------------------------------------

variable "github_owner" {
  description = "A GitHub-fiók, amelyben a környezet Argo CD-repója létrejön."
  type        = string
  default     = "vighsandor"
}

variable "product_namespaces" {
  description = "A product projekt alkalmazásainak namespace-ei. Ezeket a platform hozza létre: a product projekt cluster-szintű erőforrást (namespace-t sem) nem kezelhet."
  type        = list(string)
  default     = ["colors"]
}

locals {
  argocd_repo_apps_dir = "apps"

  # Szinkronizálási hullámok: előbb a projektek, aztán a namespace-ek, végül az
  # alkalmazások (amelyek a projektekre hivatkoznak)
  wave_projects   = "-2"
  wave_namespaces = "-1"
}

resource "github_repository" "argocd_resources" {
  name        = "${local.resource_basename}-argocd-resources"
  description = "Argo CD leírók – ${local.resource_basename} (a Terraform kezeli, kézzel ne módosítsd)"
  visibility  = "public"
  auto_init   = true # legyen main ág és első commit, mielőtt a fájlokat írjuk

  has_issues   = false
  has_projects = false
  has_wiki     = false
}

# --- Projektek ------------------------------------------------------------------------

locals {
  argocd_project_manifests = {
    "project-platform" = {
      apiVersion = "argoproj.io/v1alpha1"
      kind       = "AppProject"
      metadata = {
        name      = local.argocd_project_platform
        namespace = local.argocd_namespace
        annotations = {
          "argocd.argoproj.io/sync-wave" = local.wave_projects
          # Biztosíték: ha a fájl véletlenül eltűnik a repóból, az Argo CD ne
          # törölje a projektet (vele minden alkalmazás elérhetetlenné válna)
          "argocd.argoproj.io/sync-options" = "Prune=false"
        }
      }
      spec = {
        description = "Platformkomponensek: ingress, DNS, tanúsítványok, namespace-ek (${local.resource_basename})"
        sourceRepos = ["*"]
        destinations = [
          for ns in concat(local.platform_namespaces, var.product_namespaces) : { server = "https://kubernetes.default.svc", namespace = ns }
          if ns != local.argocd_namespace
        ]
        # CRD-k, ClusterRole-ok, webhookok, IngressClass, ClusterIssuer, Namespace
        clusterResourceWhitelist = [{ group = "*", kind = "*" }]
      }
    }

    "project-product" = {
      apiVersion = "argoproj.io/v1alpha1"
      kind       = "AppProject"
      metadata = {
        name      = local.argocd_project_product
        namespace = local.argocd_namespace
        annotations = {
          "argocd.argoproj.io/sync-wave"    = local.wave_projects
          "argocd.argoproj.io/sync-options" = "Prune=false"
        }
      }
      spec = {
        description = "A fejlesztők alkalmazásai (${local.resource_basename})"
        sourceRepos = ["*"]
        # A platform namespace-eibe nem telepíthet, minden másba igen
        destinations = concat(
          [for ns in local.platform_namespaces : { server = "https://kubernetes.default.svc", namespace = "!${ns}" }],
          [{ server = "https://kubernetes.default.svc", namespace = "*" }],
        )
        # Cluster-szintű erőforrás nincs: clusterResourceWhitelist nincs megadva.
        # (A namespace-eket a platform adja: product-namespaces.)

        # A projekthez kötött szerepkör: a fejlesztők csoportja ebben a
        # projektben mindent kezelhet. Több product projektnél mindegyik a saját
        # csapatát kapja, a globális RBAC-hoz nem kell nyúlni.
        roles = [{
          name        = "developer"
          description = "Fejlesztők: a product projekt alkalmazásainak teljes kezelése"
          groups      = [azuread_group.env["developers"].object_id]
          policies = [
            "p, proj:${local.argocd_project_product}:developer, applications, *, ${local.argocd_project_product}/*, allow",
            "p, proj:${local.argocd_project_product}:developer, logs, get, ${local.argocd_project_product}/*, allow",
          ]
        }]
      }
    }
  }
}

# --- Application-ök -----------------------------------------------------------------
# A komponensek leírása a saját fájljukban van (ingress.tf, external-dns.tf,
# cert-manager.tf, demo-app.tf); itt egységes Application-ökké alakítom őket.
# Minden Application:
#  - a platform vagy a product projektben van,
#  - AutoSync (prune + selfHeal), újrapróbálással (a CRD-kre váró alkalmazások
#    maguktól beállnak),
#  - finalizerrel: törléskor az Argo CD a létrehozott erőforrásokat is törli.

locals {
  argocd_applications = {
    for name, app in tomap({
      "product-namespaces" = local.app_product_namespaces
      "traefik"            = local.app_traefik
      "external-dns"       = local.app_external_dns
      "cert-manager"       = local.app_cert_manager
      "cluster-issuer"     = local.app_cluster_issuer
      "colors"             = local.app_colors
    }) : name => app if name != "colors" || var.demo_app_enabled
  }

  argocd_application_manifests = {
    for name, app in local.argocd_applications : name => {
      apiVersion = "argoproj.io/v1alpha1"
      kind       = "Application"
      metadata = {
        name        = name
        namespace   = local.argocd_namespace
        finalizers  = ["resources-finalizer.argocd.argoproj.io"]
        annotations = { "argocd.argoproj.io/sync-wave" = app.wave }
      }
      spec = {
        project = app.project
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = app.namespace
        }
        source = merge(
          {
            repoURL        = app.repo_url
            targetRevision = app.revision
            helm           = { valuesObject = yamldecode(app.values) }
          },
          app.chart != "" ? { chart = app.chart } : { path = "." },
        )
        ignoreDifferences = yamldecode(app.ignore_differences)
        syncPolicy = {
          automated = { enabled = true, prune = true, selfHeal = true }
          # A platformkomponensek namespace-ét az Argo CD hozza létre; a product
          # alkalmazásokét a platform (product-namespaces), mert a product
          # projekt namespace-t sem hozhat létre
          syncOptions = concat(app.project == local.argocd_project_platform ? ["CreateNamespace=true"] : [], app.sync_options)
          retry = {
            limit   = 10
            backoff = { duration = "15s", factor = 2, maxDuration = "5m" }
          }
        }
      }
    }
  }

  # A repóba kerülő összes fájl tartalma (YAML): apps/<név>.yaml
  argocd_repo_files = merge(
    { for name, m in local.argocd_project_manifests : name => yamlencode(m) },
    { for name, m in local.argocd_application_manifests : name => yamlencode(m) },
  )
}

# A product-alkalmazások namespace-ei (platform projekt, bedag/raw)
locals {
  app_product_namespaces = {
    project   = local.argocd_project_platform
    namespace = "kube-system" # a Namespace cluster-szintű; ez csak a cél megadása
    wave      = local.wave_namespaces
    repo_url  = "https://bedag.github.io/helm-charts"
    chart     = "raw"
    revision  = "2.0.2"
    values = yamlencode({
      resources = [for ns in var.product_namespaces : {
        apiVersion = "v1"
        kind       = "Namespace"
        metadata = {
          name   = ns
          labels = { "platform.project-x/product" = "true" }
          # Biztosíték: egy namespace törlése mindent visz, ami benne van
          annotations = { "argocd.argoproj.io/sync-options" = "Delete=false" }
        }
      }]
    })
    sync_options       = []
    ignore_differences = yamlencode([])
  }
}

resource "github_repository_file" "argocd" {
  for_each = local.argocd_repo_files

  repository          = github_repository.argocd_resources.name
  branch              = "main"
  file                = "${local.argocd_repo_apps_dir}/${each.key}.yaml"
  content             = each.value
  commit_message      = "Terraform: ${each.key} (${local.resource_basename})"
  overwrite_on_create = true
}
