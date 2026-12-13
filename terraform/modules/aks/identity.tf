# -----------------------------------------------------------------------------
# A cluster (control plane) identitása és a joga a node-alhálózaton.
# Saját VNet mellett előre kell létrehozni, hogy a cluster létrehozása előtt
# jogot kaphasson az alhálózaton (Network Contributor).
# -----------------------------------------------------------------------------

resource "azurerm_user_assigned_identity" "aks" {
  name                = "${var.resource_basename}-aks"
  resource_group_name = azurerm_resource_group.aks.name
  location            = azurerm_resource_group.aks.location
  tags                = var.tags
}

resource "azurerm_role_assignment" "aks_subnet_network_contributor" {
  scope                = azurerm_subnet.aks_nodes.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
  principal_type       = "ServicePrincipal"
}
