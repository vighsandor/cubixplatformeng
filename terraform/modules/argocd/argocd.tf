# -----------------------------------------------------------------------------
# Argo CD: telepítés (Helm)
#
# A modul csak az Argo CD-t adja. Hogy mit telepít az Argo CD a clusterbe, az
# az aks-baseline modul dolga (gyökér-alkalmazás és platform-alapcsomag).
# A bejelentkezés (Entra ID-alkalmazás) az entra.tf-ben van.
# -----------------------------------------------------------------------------

locals {
  url = "https://${var.hostname}"
}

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
