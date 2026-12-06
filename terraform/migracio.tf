# -----------------------------------------------------------------------------
# 7. hét: modulokba szervezés – az erőforrások új címe a state-ben
#
# A modulba költözött erőforrás címe megváltozik
# (azurerm_kubernetes_cluster.aks -> module.aks.azurerm_kubernetes_cluster.aks).
# A moved blokkok nélkül a Terraform a régi címet törölné, az újat
# létrehozná, ami egy futó környezetben az AKS, a DNS-zóna és az identitások
# újraépítését jelentené. A moved blokkokkal csak a címük változik, az Azure-ban
# semmi. Új (üres state-ű) környezetben ezek a blokkok nem csinálnak semmit.
#
# Az Argo CD-s rész (a környezet repójába írt leírók) nem költözik: a régi
# fájlok (projektek, egyenkénti Application-ök) helyére az aks-baseline.yaml
# kerül, a többit a chart adja. (A 4–6. hét removed blokkjait kivettem: azok az
# erőforrások egyik környezet state-jében sincsenek már benne.)
# -----------------------------------------------------------------------------

# --- AKS (modules/aks) ------------------------------------------------------------

moved {
  from = azurerm_resource_group.aks
  to   = module.aks.azurerm_resource_group.aks
}

moved {
  from = azurerm_virtual_network.aks
  to   = module.aks.azurerm_virtual_network.aks
}

moved {
  from = azurerm_subnet.aks_nodes
  to   = module.aks.azurerm_subnet.aks_nodes
}

moved {
  from = azurerm_user_assigned_identity.aks
  to   = module.aks.azurerm_user_assigned_identity.aks
}

moved {
  from = azurerm_role_assignment.aks_subnet_network_contributor
  to   = module.aks.azurerm_role_assignment.aks_subnet_network_contributor
}

moved {
  from = azurerm_kubernetes_cluster.aks
  to   = module.aks.azurerm_kubernetes_cluster.aks
}

moved {
  from = azurerm_role_assignment.aks
  to   = module.aks.azurerm_role_assignment.groups
}

moved {
  from = azurerm_role_assignment.aks_pipeline
  to   = module.aks.azurerm_role_assignment.admin_service_principals
}

# --- DNS és External DNS-identitás (modules/dns) ------------------------------------

moved {
  from = azurerm_resource_group.dns
  to   = module.dns.azurerm_resource_group.dns
}

moved {
  from = azurerm_dns_zone.env
  to   = module.dns.azurerm_dns_zone.env
}

moved {
  from = azurerm_dns_ns_record.delegation
  to   = module.dns.azurerm_dns_ns_record.delegation
}

moved {
  from = azurerm_user_assigned_identity.external_dns
  to   = module.dns.azurerm_user_assigned_identity.external_dns
}

moved {
  from = azurerm_federated_identity_credential.external_dns
  to   = module.dns.azurerm_federated_identity_credential.external_dns
}

moved {
  from = azurerm_role_assignment.external_dns_zone_contributor
  to   = module.dns.azurerm_role_assignment.external_dns_zone_contributor
}

# --- Argo CD (modules/argocd) -------------------------------------------------------

moved {
  from = azuread_application.argocd
  to   = module.argocd.azuread_application.argocd
}

moved {
  from = azuread_application_federated_identity_credential.argocd
  to   = module.argocd.azuread_application_federated_identity_credential.argocd
}

moved {
  from = helm_release.argocd
  to   = module.argocd.helm_release.argocd
}

moved {
  from = time_sleep.argocd_app_cleanup
  to   = module.argocd.time_sleep.app_cleanup
}

# --- GitOps: a környezet repója és a gyökér-alkalmazás (modules/aks-baseline) -------

moved {
  from = github_repository.argocd_resources
  to   = module.aks_baseline.github_repository.argocd_resources
}

moved {
  from = helm_release.root_app
  to   = module.aks_baseline.helm_release.root_app
}

# A demóalkalmazás leírója ugyanott marad (apps/colors.yaml), csak külön
# erőforrás lett (a fejlesztőcsapat alkalmazása, nem a platformé)
moved {
  from = github_repository_file.argocd["colors"]
  to   = github_repository_file.colors[0]
}
