# -----------------------------------------------------------------------------
# Argo CD – a modules/argocd felhasználása: telepítés és Entra ID-bejelentkezés
# -----------------------------------------------------------------------------

variable "argocd_admin_enabled" {
  description = "Él-e a helyi admin fiók (vészhelyzeti belépés). Alapból kikapcsolva: a belépés Entra ID-vel történik."
  type        = bool
  default     = false
}

module "argocd" {
  source = "./modules/argocd"

  resource_basename = local.resource_basename
  hostname          = "argocd.${module.dns.zone.name}"
  tenant_id         = data.azurerm_client_config.current.tenant_id
  oidc_issuer_url   = module.aks.cluster.oidc_issuer_url
  admin_enabled     = var.argocd_admin_enabled

  # Az Entra ID-alkalmazás tulajdonosai: a platformadminok és a pipeline
  app_owners = concat(
    [for upn in values(var.platform_admins) : data.azuread_user.member[upn].object_id],
    [for sp in values(var.platform_admin_service_principals) : data.azuread_service_principal.member[sp].object_id],
  )

  # Globális jogok: platformadminok = admin; fejlesztők, olvasók = olvasás.
  # A fejlesztők írási joga a product projekt szerepkörében van (aks-baseline).
  admin_group_ids    = [azuread_group.env["platform_admins"].object_id]
  readonly_group_ids = [azuread_group.env["developers"].object_id, azuread_group.env["readers"].object_id]

  # Csak az RBAC-jogok életbe lépése után telepíthet a clusterre
  depends_on = [time_sleep.rbac_propagation]
}
