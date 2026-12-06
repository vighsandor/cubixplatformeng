# -----------------------------------------------------------------------------
# Az Argo CD modul kimenetei
# -----------------------------------------------------------------------------

output "namespace" {
  description = "Az Argo CD namespace-e."
  value       = helm_release.argocd.namespace
}

output "url" {
  description = "Az Argo CD felülete."
  value       = local.url
}

output "entra_app" {
  description = "Az Argo CD Entra ID-alkalmazása (App registrations)."
  value       = "${azuread_application.argocd.display_name} (client ID: ${azuread_application.argocd.client_id})"
}
