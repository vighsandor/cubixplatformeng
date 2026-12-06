# -----------------------------------------------------------------------------
# A DNS modul bemenetei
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

variable "zone_label" {
  description = "Az alzóna címkéje a szülőzónán belül (konvenció: <projekt>.<env>)."
  type        = string
}

variable "parent_zone_name" {
  description = "A szülő DNS-zóna neve (nem ez a modul kezeli)."
  type        = string
}

variable "parent_zone_resource_group" {
  description = "A szülőzóna resource groupja."
  type        = string
}

# --- Az External DNS identitása -------------------------------------------------

variable "external_dns_identity_resource_group_name" {
  description = "Ahová az External DNS managed identityje kerül (a cluster resource groupja)."
  type        = string
}

variable "oidc_issuer_url" {
  description = "A cluster OIDC-kibocsátója: a federated credential ezt fogadja el."
  type        = string
}

variable "external_dns_namespace" {
  description = "Az External DNS namespace-e (az aks-baseline chart konvenciója)."
  type        = string
  default     = "external-dns"
}

variable "external_dns_service_account" {
  description = "Az External DNS service accountja (az aks-baseline chart konvenciója)."
  type        = string
  default     = "external-dns"
}
