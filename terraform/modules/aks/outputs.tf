# -----------------------------------------------------------------------------
# Az AKS modul kimenetei: egész objektumok
#
# Amit a modul létrehoz, azt egyben adja ki (pl. a teljes cluster-erőforrást),
# így a felhasználó azt veszi ki belőle, amire szüksége van
# (module.aks.cluster.oidc_issuer_url, module.aks.cluster.kube_config[0].host),
# és egy új igény miatt nem kell a modulhoz új outputot írni.
# A cluster objektum érzékeny mezőket is tartalmaz (kube_config): ezek a
# Terraformban érzékenyként jelölve maradnak, a plan nem írja ki őket.
# -----------------------------------------------------------------------------

output "cluster" {
  description = "A cluster (azurerm_kubernetes_cluster) teljes egészében."
  value       = azurerm_kubernetes_cluster.aks
}

output "resource_group" {
  description = "A cluster resource groupja (ide kerülhetnek a clusterhez tartozó identitások is)."
  value       = azurerm_resource_group.aks
}

output "network" {
  description = "A cluster hálózata: a VNet és a node-alhálózat."
  value = {
    vnet        = azurerm_virtual_network.aks
    node_subnet = azurerm_subnet.aks_nodes
  }
}
