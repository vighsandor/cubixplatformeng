# -----------------------------------------------------------------------------
# A DNS modul kimenetei: egész objektumok (lásd az aks modul outputs.tf-jét)
# -----------------------------------------------------------------------------

output "zone" {
  description = "A környezet DNS-zónája (azurerm_dns_zone), pl. zone.name = project-x.sbx.vighsandor.az.cubix-pe.hu."
  value       = azurerm_dns_zone.env
}

output "resource_group" {
  description = "A DNS-zóna resource groupja."
  value       = azurerm_resource_group.dns
}

output "external_dns_identity" {
  description = "Az External DNS managed identityje (client_id: a service account annotációjába)."
  value       = azurerm_user_assigned_identity.external_dns
}
