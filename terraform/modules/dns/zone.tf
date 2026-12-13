# -----------------------------------------------------------------------------
# A környezet DNS-zónája: resource group, alzóna és az NS-delegáció a
# szülőzónában (a szülőzónát nem ez a modul kezeli, csak olvassa).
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
