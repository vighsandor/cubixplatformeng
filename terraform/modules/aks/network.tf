# -----------------------------------------------------------------------------
# Hálózat: a cluster saját VNet-je és a node-ok alhálózata
# -----------------------------------------------------------------------------

resource "azurerm_virtual_network" "aks" {
  name                = "${var.resource_basename}-network"
  resource_group_name = azurerm_resource_group.aks.name
  location            = azurerm_resource_group.aks.location
  address_space       = [var.vnet_address_space]
  tags                = var.tags
}

resource "azurerm_subnet" "aks_nodes" {
  name                 = "${var.resource_basename}-aks-nodes"
  resource_group_name  = azurerm_resource_group.aks.name
  virtual_network_name = azurerm_virtual_network.aks.name
  address_prefixes     = [var.node_subnet_prefix]
}
