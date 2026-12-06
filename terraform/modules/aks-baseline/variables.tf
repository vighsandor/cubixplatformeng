# -----------------------------------------------------------------------------
# Az aks-baseline modul bemenetei
# -----------------------------------------------------------------------------

variable "resource_basename" {
  description = "Az erőforrásnevek alapja: <projekt>-<env>."
  type        = string
}

variable "argocd_namespace" {
  description = "Az Argo CD namespace-e (ide kerülnek az Application-ök)."
  type        = string
}

variable "chart_repo_url" {
  description = "Az aks-baseline Helm chart git-repója."
  type        = string
}

variable "chart_revision" {
  description = "A chart verziója a repóban: ág (pl. platformeng-w3) vagy tag (pl. week7-baseline)."
  type        = string
}

variable "chart_path" {
  description = "A chart könyvtára a repón belül."
  type        = string
  default     = "."
}

variable "values" {
  description = "Az aks-baseline chart bemenete (values). A formátumát a chart values.schema.json-ja ellenőrzi."
  type        = any
}

variable "apps_dir" {
  description = "A környezet Argo CD-repóján belül a könyvtár, amelyet a gyökér-alkalmazás figyel."
  type        = string
  default     = "apps"
}
