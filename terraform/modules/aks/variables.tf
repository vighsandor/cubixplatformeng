# -----------------------------------------------------------------------------
# Az AKS modul bemenetei
# Konvenció: minden modul a resource_basename-ből (<projekt>-<env>) képzi az
# erőforrásai nevét, így a modulon belül nem kell nevet kitalálni.
# -----------------------------------------------------------------------------

variable "resource_basename" {
  description = "Az erőforrásnevek alapja: <projekt>-<env>."
  type        = string
}

variable "location" {
  description = "Azure-régió."
  type        = string
}

variable "tags" {
  description = "Minden erőforrásra kerülő címkék."
  type        = map(string)
  default     = {}
}

variable "tenant_id" {
  description = "Az Entra ID tenant, amelyből a cluster a felhasználókat hitelesíti."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes-verzió."
  type        = string
}

variable "node_vm_size" {
  description = "A system node pool VM-mérete."
  type        = string
}

variable "node_count" {
  description = "A system node pool node-jainak száma."
  type        = number
}

variable "vnet_address_space" {
  description = "A cluster saját VNet-tartománya (környezetenként át nem fedő /12)."
  type        = string
}

variable "node_subnet_prefix" {
  description = "A node-alhálózat tartománya (a VNet-tartományon belül)."
  type        = string
}

variable "group_role_assignments" {
  description = "Csoportok jogai a clusteren: kulcs => { principal_id (Entra ID-csoport object ID), role }. Jog csak csoportnak, személynek soha."
  type = map(object({
    principal_id = string
    role         = string
  }))
  default = {}
}

variable "admin_service_principals" {
  description = "Gépi cluster-adminok (pl. a pipeline identitása): név => service principal object ID. Közvetlen RBAC Cluster Admin jogot kapnak."
  type        = map(string)
  default     = {}
}
