# -----------------------------------------------------------------------------
# Az External DNS Azure-oldali identitása, titok nélkül: managed identity,
# workload identity federation (a cluster OIDC-kibocsátója és az External DNS
# service accountja), és a legkisebb jog: DNS Zone Contributor csak a saját
# alzónán. A Kubernetesen belüli External DNS-t az aks-baseline chart telepíti;
# ehhez a modul kimenete (external_dns_identity) adja a client ID-t.
# -----------------------------------------------------------------------------

resource "azurerm_user_assigned_identity" "external_dns" {
  name                = "${var.resource_basename}-externaldns"
  resource_group_name = var.external_dns_identity_resource_group_name
  location            = var.location
  tags                = var.tags
}

resource "azurerm_federated_identity_credential" "external_dns" {
  name                      = "external-dns"
  user_assigned_identity_id = azurerm_user_assigned_identity.external_dns.id
  issuer                    = var.oidc_issuer_url
  subject                   = "system:serviceaccount:${var.external_dns_namespace}:${var.external_dns_service_account}"
  audience                  = ["api://AzureADTokenExchange"]
}

resource "azurerm_role_assignment" "external_dns_zone_contributor" {
  scope                = azurerm_dns_zone.env.id
  role_definition_name = "DNS Zone Contributor"
  principal_id         = azurerm_user_assigned_identity.external_dns.principal_id
  principal_type       = "ServicePrincipal"
}
