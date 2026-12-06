# -----------------------------------------------------------------------------
# AKS building block: resource group, saját VNet, a cluster identitása és a
# cluster (Entra ID + Azure RBAC, helyi fiókok nélkül, workload identityvel).
# Bármely projekt felhasználhatja, amelynek AKS kell: a DNS, az Argo CD és a
# platformkomponensek külön modulokban vannak.
# -----------------------------------------------------------------------------

resource "azurerm_resource_group" "aks" {
  name     = "${var.resource_basename}-aks"
  location = var.location
  tags     = var.tags
}

# --- Hálózat: saját VNet és alhálózat a node-oknak ------------------------------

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

# A cluster (control plane) identitása. Saját VNet mellett előre kell
# létrehozni, hogy a cluster előtt jogot kaphasson az alhálózaton.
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

# --- A cluster ------------------------------------------------------------------

resource "azurerm_kubernetes_cluster" "aks" {
  name                = var.resource_basename
  resource_group_name = azurerm_resource_group.aks.name
  location            = azurerm_resource_group.aks.location
  dns_prefix          = "${var.resource_basename}-dns"
  node_resource_group = "${azurerm_resource_group.aks.name}-nodes"

  kubernetes_version        = var.kubernetes_version
  sku_tier                  = "Free"
  automatic_upgrade_channel = null # = none: a frissítést kézben tartom
  node_os_upgrade_channel   = "None"

  node_provisioning_profile {
    mode = "Manual"
  }

  default_node_pool {
    name           = "system"
    node_count     = var.node_count
    vm_size        = var.node_vm_size
    os_sku         = "Ubuntu"
    vnet_subnet_id = azurerm_subnet.aks_nodes.id

    # Az Azure alapértéke; enélkül minden plan módosítást mutatna
    upgrade_settings {
      max_surge = "10%"
    }
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    service_cidr        = "10.0.0.0/16"
    dns_service_ip      = "10.0.0.10"
  }

  # Entra ID-hitelesítés Azure RBAC jogosultságkezeléssel, helyi fiókok nélkül
  role_based_access_control_enabled = true
  azure_active_directory_role_based_access_control {
    tenant_id              = var.tenant_id
    admin_group_object_ids = []
    azure_rbac_enabled     = true
  }
  local_account_disabled = true

  # Workload identity federation (External DNS, Argo CD) előfeltételei
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  tags = var.tags

  depends_on = [azurerm_role_assignment.aks_subnet_network_contributor]
}
