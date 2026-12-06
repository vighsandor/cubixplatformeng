# -----------------------------------------------------------------------------
# A DNS modul kimenetei
# -----------------------------------------------------------------------------

output "zone_name" {
  description = "A környezet DNS-zónája (pl. project-x.sbx.vighsandor.az.cubix-pe.hu)."
  value       = azurerm_dns_zone.env.name
}

output "zone_id" {
  description = "A DNS-zóna Azure-azonosítója."
  value       = azurerm_dns_zone.env.id
}

output "resource_group_name" {
  description = "A DNS-zóna resource groupja."
  value       = azurerm_resource_group.dns.name
}

output "external_dns_client_id" {
  description = "Az External DNS managed identityjének client ID-ja (a service account annotációjába)."
  value       = azurerm_user_assigned_identity.external_dns.client_id
}

output "external_dns_identity_name" {
  description = "Az External DNS managed identityjének neve."
  value       = azurerm_user_assigned_identity.external_dns.name
}
