# -----------------------------------------------------------------------------
# Az Argo CD Entra ID-bejelentkezése titok nélkül.
#
# App registration az Argo CD-nek. Titkos kulcs nincs: az argocd-server
# workload identityvel (federated credential) igazolja magát az Entra ID felé.
# Service principal (Enterprise application) nem kell: a tenantbeli példányt az
# Entra ID az első belépéskor magától létrehozza.
# -----------------------------------------------------------------------------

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
