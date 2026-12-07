# -----------------------------------------------------------------------------
# Argo CD: telepítés, Entra ID-bejelentkezés és az app of apps gyökere
#
# A Terraform közvetlenül csak két dolgot telepít a clusterbe: az Argo CD-t
# (Helm) és a gyökér-alkalmazást (cluster-root-app). Minden mást – a
# projekteket, a platformkomponensek és a demóalkalmazás Application-jeit – a
# Terraform a környezet saját GitHub-repójába írja (argocd-repo.tf), és az
# Argo CD onnan, gitből veszi (app of apps). Az Argo CD folyamatosan összeveti
# a gitben leírt és a valós állapotot, és automatikusan vissza is állítja.
# -----------------------------------------------------------------------------

variable "argocd_admin_enabled" {
  description = "Él-e a helyi admin fiók (vészhelyzeti belépés). Alapból kikapcsolva: a belépés Entra ID-vel történik."
  type        = bool
  default     = false
}

locals {
  argocd_namespace = "argocd"
  argocd_hostname  = "argocd.${azurerm_dns_zone.env.name}"
  argocd_url       = "https://${local.argocd_hostname}"

  # A projektek nevei: a platform a közös infrastruktúra, a product a
  # fejlesztők alkalmazásai
  argocd_project_platform = "platform"
  argocd_project_product  = "product"

  # A platformkomponensek namespace-ei: a product projekt ezekbe nem telepíthet
  platform_namespaces = ["argocd", "kube-system", "ingress-controller", "external-dns", "cert-manager"]
}

# --- Entra ID-bejelentkezés -----------------------------------------------------
# App registration az Argo CD-nek. Titkos kulcs nincs: az argocd-server workload
# identityvel (federated credential) igazolja magát az Entra ID felé.

locals {
  # Az alkalmazás tulajdonosai: a platformadminok és a pipeline identitása
  # (a pipeline-nak tulajdonosként kell kezelnie a federated credentialt)
  argocd_app_owners = concat(
    [for upn in values(var.platform_admins) : data.azuread_user.member[upn].object_id],
    [for sp in values(var.platform_admin_service_principals) : data.azuread_service_principal.member[sp].object_id],
  )
}

resource "azuread_application" "argocd" {
  display_name     = "${local.resource_basename}-argocd"
  sign_in_audience = "AzureADMyOrg"
  owners           = local.argocd_app_owners

  # A tokenbe kerüljenek bele a felhasználó biztonsági csoportjai: az Argo CD
  # RBAC ezek alapján osztja ki a szerepköröket (lásd lent: policy.csv)
  group_membership_claims = ["SecurityGroup"]

  web {
    redirect_uris = ["${local.argocd_url}/auth/callback"]
  }

  # Az argocd CLI bejelentkezése (argocd login --sso)
  public_client {
    redirect_uris = ["http://localhost:8085/auth/callback"]
  }

  required_resource_access {
    resource_app_id = "00000003-0000-0000-c000-000000000000" # Microsoft Graph
    resource_access {
      id   = "e1fe6dd8-ba31-4d61-89e7-88639da4683d" # User.Read (delegated)
      type = "Scope"
    }
  }
}

# Service principal (Enterprise application) nem kell: az Argo CD az Entra ID
# OIDC-bejelentkezéshez csak az app registrationt (client ID) és a federated
# credentialt használja. A tenantbeli példányt az Entra ID az első belépéskor
# (consent) magától létrehozza, és az alkalmazás törlésekor vele együtt törli.

resource "azuread_application_federated_identity_credential" "argocd" {
  application_id = azuread_application.argocd.id
  display_name   = "argocd-server"
  description    = "Az argocd-server service account workload identityje (${local.resource_basename})"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  subject        = "system:serviceaccount:${local.argocd_namespace}:argocd-server"
}

# --- Argo CD telepítése -----------------------------------------------------------

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "10.18.2"
  namespace        = local.argocd_namespace
  create_namespace = true

  # sikertelen telepítésnél a Helm visszagörgeti és feltakarítja a release-t
  atomic          = true
  cleanup_on_fail = true

  values = [yamlencode({
    global = { domain = local.argocd_hostname }

    # A Dex-re nincs szükség: az Argo CD közvetlenül az Entra ID-hez fordul (OIDC)
    dex = { enabled = false }

    configs = {
      # A TLS-t a Traefik zárja le, az argocd-server mögötte HTTP-n fut
      params = { "server.insecure" = true }

      cm = {
        "admin.enabled" = var.argocd_admin_enabled
        "oidc.config" = yamlencode({
          name                   = "Entra ID"
          issuer                 = "https://login.microsoftonline.com/${data.azurerm_client_config.current.tenant_id}/v2.0"
          clientID               = azuread_application.argocd.client_id
          azure                  = { useWorkloadIdentity = true }
          requestedIDTokenClaims = { groups = { essential = true } }
          requestedScopes        = ["openid", "profile", "email"]
        })
      }

      # Globális jogosultság a környezet Entra ID-csoportjai alapján (object ID):
      #  - platform-admins: admin (minden)
      #  - developers, readers: olvasás mindenhol
      # A fejlesztők írási joga a product projekthez kötődik, ezért ott, az
      # AppProject szerepköreiben van megadva (argocd-repo.tf): így minden
      # product projekt a saját csapatához rendelheti a jogokat.
      # Aki egyik csoportnak sem tagja, be tud lépni, de semmit nem lát.
      rbac = {
        "policy.default" = ""
        "scopes"         = "[groups]"
        "policy.csv"     = <<-EOT
          g, ${azuread_group.env["platform_admins"].object_id}, role:admin
          g, ${azuread_group.env["developers"].object_id}, role:readonly
          g, ${azuread_group.env["readers"].object_id}, role:readonly
        EOT
      }
    }

    server = {
      # Workload identity: a tokent az Entra ID-tól titok nélkül kapja
      podLabels = { "azure.workload.identity/use" = "true" }
      serviceAccount = {
        annotations = { "azure.workload.identity/client-id" = azuread_application.argocd.client_id }
      }

      ingress = {
        enabled          = true
        ingressClassName = "traefik"
        annotations      = { "cert-manager.io/cluster-issuer" = "letsencrypt" }
        tls              = true # a tanúsítványt a cert-manager teszi az argocd-server-tls secretbe
      }
    }
  })]

  depends_on = [
    time_sleep.rbac_propagation,
    azuread_application_federated_identity_credential.argocd,
  ]
}

# --- A finalizerek miatti lebontási sorrend --------------------------------------
# A finalizer kétélű fegyver: ha az Argo CD-t előbb törlöm, mint az
# Application-öket, a finalizerek a végtelenségig várnak (nincs, aki
# feldolgozza őket). A lebontás sorrendje ezért: gyökér-alkalmazás (és vele
# kaszkádban minden Application és erőforrás) -> várakozás -> Argo CD.
# Létrehozáskor ez a várakozás nem lassít (create_duration nincs).
resource "time_sleep" "argocd_app_cleanup" {
  destroy_duration = "180s"

  depends_on = [helm_release.argocd]
}

# --- Az app of apps gyökere ---------------------------------------------------------
# Az egyetlen Application, amelyet a Terraform közvetlenül a clusterbe tesz.
# A környezet GitHub-repójának apps/ könyvtárát figyeli: ami ott van (projektek,
# Application-ök), azt létrehozza, ami onnan eltűnik, azt törli (prune).
# A default projektben van, mert a platform és a product projekt is gitből jön,
# így a gyökér létrehozásakor még nem léteznek.
resource "helm_release" "root_app" {
  name       = "cluster-root-app"
  repository = "https://bedag.github.io/helm-charts"
  chart      = "raw"
  version    = "2.0.2"
  namespace  = local.argocd_namespace

  atomic          = true
  cleanup_on_fail = true

  values = [yamlencode({
    resources = [{
      apiVersion = "argoproj.io/v1alpha1"
      kind       = "Application"
      metadata = {
        name       = "cluster-root-app"
        namespace  = local.argocd_namespace
        finalizers = ["resources-finalizer.argocd.argoproj.io"]
      }
      spec = {
        project = "default"
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = local.argocd_namespace
        }
        source = {
          repoURL        = github_repository.argocd_resources.http_clone_url
          targetRevision = "HEAD"
          path           = local.argocd_repo_apps_dir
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

  depends_on = [
    helm_release.argocd,
    time_sleep.argocd_app_cleanup, # lebontáskor: előbb a gyökér, utána a várakozás
    github_repository_file.argocd, # a repóban már ott vannak a leírók
  ]
}
