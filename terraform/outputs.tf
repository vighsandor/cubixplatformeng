# -----------------------------------------------------------------------------
# Kimenetek: az átadó üzenethez és a hibakereséshez
# -----------------------------------------------------------------------------

output "environment" {
  value = terraform.workspace
}

output "aks_resource_group" {
  value = module.aks.resource_group_name
}

output "aks_name" {
  value = module.aks.name
}

output "dns_zone_name" {
  value = module.dns.zone_name
}

output "groups" {
  value = { for k, g in azuread_group.env : k => g.display_name }
}

output "demo_url" {
  value = var.demo_app_enabled ? "https://colors.${module.dns.zone_name}" : null
}

output "connect_commands" {
  value = <<-EOT
    az aks get-credentials -g ${module.aks.resource_group_name} -n ${module.aks.name} --overwrite-existing
    kubelogin convert-kubeconfig -l azurecli
  EOT
}

output "argocd_url" {
  description = "Az Argo CD felülete: belépés az Entra ID-fiókkal (LOG IN VIA ENTRA ID)."
  value       = module.argocd.url
}

output "argocd_entra_app" {
  description = "Az Argo CD Entra ID-alkalmazása (App registrations)."
  value       = module.argocd.entra_app
}

output "request" {
  description = "Az igénylés adatai (tfvars: request)."
  value       = terraform_data.request.output
}

output "argocd_resources_repo" {
  description = "A környezet Argo CD-repója (app of apps): apps/aks-baseline.yaml (platform) és a fejlesztők alkalmazásai."
  value       = module.aks_baseline.repository_html_url
}

output "aks_baseline_chart" {
  description = "A környezetre telepített aks-baseline chart (repó @ verzió)."
  value       = module.aks_baseline.chart
}
