# -----------------------------------------------------------------------------
# Argo CD: telepítés (Helm) és Entra ID-bejelentkezés titok nélkül
#
# A modul csak az Argo CD-t adja. Hogy mit telepít az Argo CD a clusterbe, az
# az aks-baseline modul dolga (gyökér-alkalmazás és platform-alapcsomag).
# -----------------------------------------------------------------------------

locals {
  url = "https://${var.hostname}"
}

# --- Entra ID-bejelentkezés -----------------------------------------------------
# App registration az Argo CD-nek. Titkos kulcs nincs: az argocd-server
# workload identityvel (federated credential) igazolja magát az Entra ID felé.
# Service principal (Enterprise application) nem kell: a tenantbeli példányt az
# Entra ID az első belépéskor magától létrehozza.

resource "azuread_application" "argocd" {
  display_name     = "${var.resource_basename}-argocd"
  sign_in_audience = "AzureADMyOrg"
  owners           = var.app_owners

  # A tokenbe kerüljenek bele a felhasználó biztonsági csoportjai: az Argo CD
  # RBAC (és az AppProject szerepkörök) ezek alapján osztják a jogokat
  group_membership_claims = ["SecurityGroup"]

  web {
    redirect_uris = ["${local.url}/auth/callback"]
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

resource "azuread_application_federated_identity_credential" "argocd" {
  application_id = azuread_application.argocd.id
  display_name   = "argocd-server"
  description    = "Az argocd-server service account workload identityje (${var.resource_basename})"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = var.oidc_issuer_url
  subject        = "system:serviceaccount:${var.namespace}:argocd-server"
}

# --- Argo CD telepítése -----------------------------------------------------------

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version
  namespace        = var.namespace
  create_namespace = true

  # sikertelen telepítésnél a Helm visszagörgeti és feltakarítja a release-t
  atomic          = true
  cleanup_on_fail = true

  values = [yamlencode({
    global = { domain = var.hostname }

    # A Dex-re nincs szükség: az Argo CD közvetlenül az Entra ID-hez fordul
    dex = { enabled = false }

    configs = {
      # A TLS-t a Traefik zárja le, az argocd-server mögötte HTTP-n fut
      params = { "server.insecure" = true }

      cm = {
        "admin.enabled" = var.admin_enabled
        "oidc.config" = yamlencode({
          name                   = "Entra ID"
          issuer                 = "https://login.microsoftonline.com/${var.tenant_id}/v2.0"
          clientID               = azuread_application.argocd.client_id
          azure                  = { useWorkloadIdentity = true }
          requestedIDTokenClaims = { groups = { essential = true } }
          requestedScopes        = ["openid", "profile", "email"]
        })
      }

      # Globális jogosultság Entra ID-csoportok alapján (object ID). Az írási
      # jog projektenként, az AppProject szerepköreiben van (aks-baseline).
      # Aki egyik csoportnak sem tagja, be tud lépni, de semmit nem lát.
      rbac = {
        "policy.default" = ""
        "scopes"         = "[groups]"
        "policy.csv" = join("", concat(
          [for g in var.admin_group_ids : "g, ${g}, role:admin\n"],
          [for g in var.readonly_group_ids : "g, ${g}, role:readonly\n"],
        ))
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
        annotations      = { "cert-manager.io/cluster-issuer" = var.cluster_issuer }
        tls              = true # a tanúsítványt a cert-manager teszi az argocd-server-tls secretbe
      }
    }
  })]

  depends_on = [azuread_application_federated_identity_credential.argocd]
}

# --- A finalizerek miatti lebontási sorrend --------------------------------------
# Ha az Argo CD előbb tűnne el, mint az Application-ök, a finalizereket senki
# nem dolgozná fel. Aki Application-t telepít (aks-baseline modul), ettől a
# modultól függ, így lebontáskor előbb az Application-ök mennek, aztán ez a
# 3 perces várakozás, végül az Argo CD.
resource "time_sleep" "app_cleanup" {
  destroy_duration = "180s"

  depends_on = [helm_release.argocd]
}
