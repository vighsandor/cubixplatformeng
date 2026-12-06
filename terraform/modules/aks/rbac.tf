# -----------------------------------------------------------------------------
# Jogok a clusteren (Azure RBAC)
# -----------------------------------------------------------------------------

resource "azurerm_role_assignment" "groups" {
  for_each             = var.group_role_assignments
  scope                = azurerm_kubernetes_cluster.aks.id
  role_definition_name = each.value.role
  principal_id         = each.value.principal_id
  principal_type       = "Group"
}

# Gépi cluster-adminok (a pipeline identitása) közvetlenül kapják a jogot. Egy
# új környezetnél a csoporttagság nem elég: a pipeline az AKS-tokent a futás
# elején kéri, amikor még nem tagja a most létrehozott csoportnak. A közvetlen
# hozzárendelést az Azure szerveroldalon értékeli ki, ugyanabban a futásban.
resource "azurerm_role_assignment" "admin_service_principals" {
  for_each             = var.admin_service_principals
  scope                = azurerm_kubernetes_cluster.aks.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = each.value
  principal_type       = "ServicePrincipal"
}
