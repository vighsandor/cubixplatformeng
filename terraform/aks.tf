# -----------------------------------------------------------------------------
# AKS – a modules/aks building block felhasználása
# A cluster, a hálózata és a csoportok jogai a modulban vannak; itt csak a
# környezet bemeneteit adom át.
# -----------------------------------------------------------------------------

variable "kubernetes_version" {
  description = "Kubernetes-verzió (minden környezetben ugyanaz)."
  type        = string
  default     = "1.36.3"
}

variable "node_vm_size" {
  description = "A system node pool VM-mérete."
  type        = string
  default     = "Standard_D2as_v5"
}

variable "node_count" {
  description = "A system node pool node-jainak száma."
  type        = number
  default     = 1
}

variable "vnet_address_space" {
  description = "A környezet saját, át nem fedő /12 VNet-tartománya."
  type        = string
}

variable "node_subnet_prefix" {
  description = "A node-alhálózat tartománya (a VNet-tartományon belül)."
  type        = string
}

locals {
  # A csoportok jogai a clusteren (jog csak csoportnak, személynek soha)
  aks_group_roles = {
    "platform_admins-cluster_admin" = { group = "platform_admins", role = "Azure Kubernetes Service RBAC Cluster Admin" }
    "platform_admins-cluster_user"  = { group = "platform_admins", role = "Azure Kubernetes Service Cluster User Role" }
    "developers-writer"             = { group = "developers", role = "Azure Kubernetes Service RBAC Writer" }
    "developers-cluster_user"       = { group = "developers", role = "Azure Kubernetes Service Cluster User Role" }
    "readers-reader"                = { group = "readers", role = "Azure Kubernetes Service RBAC Reader" }
    "readers-cluster_user"          = { group = "readers", role = "Azure Kubernetes Service Cluster User Role" }
  }
}

module "aks" {
  source = "./modules/aks"

  resource_basename  = local.resource_basename
  location           = var.location
  tags               = local.common_tags
  tenant_id          = data.azurerm_client_config.current.tenant_id
  kubernetes_version = var.kubernetes_version
  node_vm_size       = var.node_vm_size
  node_count         = var.node_count
  vnet_address_space = var.vnet_address_space
  node_subnet_prefix = var.node_subnet_prefix

  group_role_assignments = {
    for k, v in local.aks_group_roles : k => {
      principal_id = azuread_group.env[v.group].object_id
      role         = v.role
    }
  }
  admin_service_principals = {
    for name, sp in var.platform_admin_service_principals : name => data.azuread_service_principal.member[sp].object_id
  }

  # Biztonsági zár: rossz workspace-ben semmi nem jön létre
  depends_on = [terraform_data.workspace_guard]
}

# Az RBAC-jog és a csoporttagság néhány perc alatt lép életbe. A Kubernetesen
# belüli telepítések (Argo CD) csak ezután indulnak, különben 403-at kapnának.
# A modul belső erőforrásaira (a szerepkör-hozzárendelésekre) innen nem
# hivatkozhatok, ezért az egész modulra várok.
resource "time_sleep" "rbac_propagation" {
  create_duration = "180s"

  depends_on = [
    module.aks,
    azuread_group_member.env,
  ]
}
