# -----------------------------------------------------------------------------
# Az aks-baseline modul kimenetei
# -----------------------------------------------------------------------------

output "repository_name" {
  description = "A környezet Argo CD-repója (ide tehetik a fejlesztőcsapatok az alkalmazásaikat)."
  value       = github_repository.argocd_resources.name
}

output "repository_html_url" {
  description = "A környezet Argo CD-repójának webcíme."
  value       = github_repository.argocd_resources.html_url
}

output "apps_dir" {
  description = "A repón belül a gyökér-alkalmazás által figyelt könyvtár."
  value       = var.apps_dir
}

output "chart" {
  description = "A telepített aks-baseline chart forrása és verziója."
  value       = "${var.chart_repo_url} @ ${var.chart_revision}"
}
