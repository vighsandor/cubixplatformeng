# -----------------------------------------------------------------------------
# Demóalkalmazás (füstteszt) – Argo CD Application a product projektben.
# Igazolja, hogy a teljes lánc működik:
# Ingress -> External DNS -> DNS-rekord -> Traefik -> TLS (cert-manager) -> Pod
# -----------------------------------------------------------------------------

variable "demo_app_enabled" {
  description = "Települjön-e a colors demóalkalmazás."
  type        = bool
  default     = true
}

variable "demo_app_color" {
  description = "A colors demóalkalmazás színe (a konténerkép tagje): blue, red, green, yellow, orange, purple. Üresen a chart alapértelmezése."
  type        = string
  default     = ""

  validation {
    condition     = contains(["", "blue", "red", "green", "yellow", "orange", "purple"], var.demo_app_color)
    error_message = "A demo_app_color értéke: blue, red, green, yellow, orange vagy purple (vagy üres)."
  }
}

locals {
  app_colors = {
    project   = local.argocd_project_product
    wave      = "0"
    namespace = "colors"
    repo_url  = "oci://docker.io/ecklm/colors-demo-app"
    chart     = "" # OCI-forrásnál a chart a repó gyökerében van (path: .)
    revision  = "1.0.0"
    values = yamlencode(merge(
      {
        ingress = {
          host        = "colors.${azurerm_dns_zone.env.name}"
          annotations = { "cert-manager.io/cluster-issuer" = "letsencrypt" }
        }
      },
      var.demo_app_color != "" ? { image = { tag = var.demo_app_color } } : {},
    ))
    sync_options       = []
    ignore_differences = yamlencode([])
  }
}
