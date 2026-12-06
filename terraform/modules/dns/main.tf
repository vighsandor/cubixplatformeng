# -----------------------------------------------------------------------------
# DNS szolgáltatás: a környezet alzónája, az NS-delegáció a szülőzónában, és
# az External DNS Azure-oldali identitása (managed identity + workload
# identity federation + legkisebb jog: csak a saját alzónán).
# A Kubernetesen belüli External DNS-t az aks-baseline chart telepíti; ehhez a
# modul kimenetei adják az azonosítókat.
# -----------------------------------------------------------------------------

data "azurerm_dns_zone" "parent" {
  name                = var.parent_zone_name
  resource_group_name = var.parent_zone_resource_group
}

resource "azurerm_resource_group" "dns" {
  name     = "${var.resource_basename}-dns"
  location = var.location
  tags     = var.tags
}

resource "azurerm_dns_zone" "env" {
  name                = "${var.zone_label}.${var.parent_zone_name}"
  resource_group_name = azurerm_resource_group.dns.name
  tags                = var.tags
}

resource "azurerm_dns_ns_record" "delegation" {
  name                = var.zone_label
  zone_name           = data.azurerm_dns_zone.parent.name
  resource_group_name = data.azurerm_dns_zone.parent.resource_group_name
  ttl                 = 3600
  records             = azurerm_dns_zone.env.name_servers
  tags                = var.tags
}

# --- External DNS: identitás titok nélkül ---------------------------------------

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
