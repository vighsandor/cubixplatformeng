# -----------------------------------------------------------------------------
# Az Argo CD modul kimenetei: egész objektumok (lásd az aks modul outputs.tf-jét)
# -----------------------------------------------------------------------------

output "release" {
  description = "Az Argo CD Helm-release-e (namespace, verzió, állapot)."
  value       = helm_release.argocd
}

output "entra_app" {
  description = "Az Argo CD Entra ID-alkalmazása (azuread_application)."
  value       = azuread_application.argocd
}

output "url" {
  description = "Az Argo CD felülete."
  value       = local.url
}
