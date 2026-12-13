# -----------------------------------------------------------------------------
# DNS szolgáltatás – a modules/dns felhasználása: a környezet alzónája, az
# NS-delegáció és az External DNS Azure-oldali identitása
# -----------------------------------------------------------------------------

variable "parent_zone_name" {
  description = "A szülő (alap) DNS-zóna neve."
  type        = string
  default     = "vighsandor.az.cubix-pe.hu"
}

variable "parent_zone_resource_group" {
  description = "A szülőzóna resource groupja (nem ez a kód kezeli)."
  type        = string
  default     = "course-baseline"
}

module "dns" {
  source = "./modules/dns"

  resource_basename          = local.resource_basename
  location                   = var.location
  tags                       = local.common_tags
  zone_label                 = "${var.project_name}.${var.env_name}"
  parent_zone_name           = var.parent_zone_name
  parent_zone_resource_group = var.parent_zone_resource_group

  # Az External DNS identitása a cluster resource groupjába kerül, és a
  # cluster OIDC-kibocsátóját fogadja el
  external_dns_identity_resource_group_name = module.aks.resource_group.name
  oidc_issuer_url                           = module.aks.cluster.oidc_issuer_url
}
