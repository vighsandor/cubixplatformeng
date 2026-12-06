# -----------------------------------------------------------------------------
# Az AKS modul kimenetei: más modul csak ezeken keresztül érheti el a clustert
# -----------------------------------------------------------------------------

output "id" {
  description = "A cluster Azure-azonosítója."
  value       = azurerm_kubernetes_cluster.aks.id
}

output "name" {
  description = "A cluster neve."
  value       = azurerm_kubernetes_cluster.aks.name
}

output "resource_group_name" {
  description = "A cluster resource groupja (ide kerülhetnek a clusterhez tartozó identitások is)."
  value       = azurerm_resource_group.aks.name
}

output "location" {
  description = "A cluster régiója."
  value       = azurerm_resource_group.aks.location
}

output "oidc_issuer_url" {
  description = "A cluster OIDC-kibocsátója (workload identity federation)."
  value       = azurerm_kubernetes_cluster.aks.oidc_issuer_url
}

output "host" {
  description = "A Kubernetes API címe."
  value       = azurerm_kubernetes_cluster.aks.kube_config[0].host
  sensitive   = true
}

output "cluster_ca_certificate" {
  description = "A Kubernetes API CA-tanúsítványa (base64)."
  value       = azurerm_kubernetes_cluster.aks.kube_config[0].cluster_ca_certificate
  sensitive   = true
}

# A jogok kiosztása (role assignment) a modulon belül történik; aki a
# clusteren telepít, ettől függjön (az RBAC-jogok életbe lépése).
output "role_assignment_ids" {
  description = "A clusteren kiosztott szerepkörök azonosítói."
  value = concat(
    [for ra in azurerm_role_assignment.groups : ra.id],
    [for ra in azurerm_role_assignment.admin_service_principals : ra.id],
  )
}
