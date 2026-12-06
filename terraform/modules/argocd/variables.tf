# -----------------------------------------------------------------------------
# Az Argo CD modul bemenetei
# -----------------------------------------------------------------------------

variable "resource_basename" {
  description = "Az erőforrásnevek alapja: <projekt>-<env>."
  type        = string
}

variable "hostname" {
  description = "Az Argo CD felületének hosztneve (pl. argocd.<zóna>)."
  type        = string
}

variable "namespace" {
  description = "Az Argo CD namespace-e."
  type        = string
  default     = "argocd"
}

variable "chart_version" {
  description = "Az argo-cd Helm chart verziója."
  type        = string
  default     = "10.18.2"
}

variable "tenant_id" {
  description = "Az Entra ID tenant (OIDC-bejelentkezés)."
  type        = string
}

variable "oidc_issuer_url" {
  description = "A cluster OIDC-kibocsátója: az argocd-server workload identityjéhez."
  type        = string
}

variable "app_owners" {
  description = "Az Entra ID-alkalmazás tulajdonosainak object ID-jai (platformadminok, pipeline)."
  type        = list(string)
  default     = []
}

variable "admin_group_ids" {
  description = "Entra ID-csoportok (object ID), amelyek role:admin jogot kapnak az Argo CD-ben."
  type        = list(string)
  default     = []
}

variable "readonly_group_ids" {
  description = "Entra ID-csoportok (object ID), amelyek role:readonly jogot kapnak. Az írási jog az AppProject szerepköreiben van (aks-baseline chart)."
  type        = list(string)
  default     = []
}

variable "admin_enabled" {
  description = "Él-e a helyi admin fiók (vészhelyzeti belépés)."
  type        = bool
  default     = false
}

variable "cluster_issuer" {
  description = "A cert-manager ClusterIssuer neve, amely az Argo CD tanúsítványát kiállítja (az aks-baseline chart konvenciója)."
  type        = string
  default     = "letsencrypt"
}
