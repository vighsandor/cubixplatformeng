# -----------------------------------------------------------------------------
# Az aks-baseline modul kimenetei: egész objektumok (lásd az aks modul
# outputs.tf-jét)
# -----------------------------------------------------------------------------

output "repository" {
  description = "A környezet Argo CD-repója (github_repository): ide tehetik a fejlesztőcsapatok az alkalmazásaikat."
  value       = github_repository.argocd_resources
}

output "apps_dir" {
  description = "A repón belül a gyökér-alkalmazás által figyelt könyvtár."
  value       = var.apps_dir
}

output "chart" {
  description = "A telepített aks-baseline chart forrása."
  value = {
    repo_url = var.chart_repo_url
    path     = var.chart_path
    revision = var.chart_revision
  }
}
