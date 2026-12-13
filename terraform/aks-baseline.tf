# -----------------------------------------------------------------------------
# A platform Kubernetesen belüli része: az aks-baseline Helm chart
#
# A Terraform már nem írja le egyenként a platformkomponenseket (Traefik,
# cert-manager, External DNS, projektek): ezek az aks-baseline chartban vannak
# (ebben a repóban: charts/aks-baseline). A Terraform a modules/aks-baseline modullal csak a
# környezet Argo CD-repóját és a gyökér-alkalmazást hozza létre, és átadja a
# chartnak a környezetfüggő bemenetet: azonosítókat, címeket, csoportokat.
# -----------------------------------------------------------------------------

variable "aks_baseline_repo_url" {
  description = "Az aks-baseline Helm chartot tartalmazó git-repó (ez a repó)."
  type        = string
  default     = "https://github.com/vighsandor/cubixplatformeng.git"
}

variable "aks_baseline_path" {
  description = "A chart könyvtára a repón belül."
  type        = string
  default     = "charts/aks-baseline"
}

variable "aks_baseline_revision" {
  description = "A chart verziója: ág, tag vagy commit. Alapból a fő ág, mert a chart ebben a repóban, ugyanazzal a PR-folyamattal változik, mint a Terraform-kód; a pull request környezete a PR commitját kapja (ephemeral-env.yml)."
  type        = string
  default     = "platformeng-w3"
}

variable "product_namespaces" {
  description = "A product projekt alkalmazásainak namespace-ei. A platform (az aks-baseline) hozza létre őket: a product projekt namespace-t sem kezelhet."
  type        = list(string)
  default     = ["colors"]
}

variable "acme_email" {
  description = "A Let's Encrypt értesítési címe."
  type        = string
  default     = "platformengineer@vighsandor.hu"
}

# Irányított szabadság: a Let's Encrypt környezete nem bemenet, hanem
# konvencióból számolt érték. Megbízható (production) tanúsítvány csak a prod
# környezetnek jár, minden más a staging végpontot használja (bőkezű rate limit).
locals {
  letsencrypt_environment = var.env_name == "prod" ? "production" : "staging"
}

module "aks_baseline" {
  source = "./modules/aks-baseline"

  resource_basename = local.resource_basename
  argocd_namespace  = module.argocd.release.namespace
  chart_repo_url    = var.aks_baseline_repo_url
  chart_path        = var.aks_baseline_path
  chart_revision    = var.aks_baseline_revision

  # A chart bemenete: csak ami környezetenként változik (a többi konvenció a
  # chartban). A formátumot a chart values.schema.json-ja ellenőrzi.
  values = {
    projects = {
      product = {
        developerGroups = [azuread_group.env["developers"].object_id]
        namespaces      = var.product_namespaces
      }
    }
    apps = {
      certManager = {
        letsencryptContactEmail = var.acme_email
        letsencryptEnvironment  = local.letsencrypt_environment
      }
      externalDns = {
        txtOwnerId    = replace(module.dns.zone.name, ".", "-")
        domainFilters = [module.dns.zone.name]
        azure = {
          tenantId                 = data.azurerm_client_config.current.tenant_id
          subscriptionId           = data.azurerm_client_config.current.subscription_id
          dnsResourceGroupName     = module.dns.resource_group.name
          workloadIdentityClientId = module.dns.external_dns_identity.client_id
        }
      }
    }
  }

  # Lebontáskor előbb a gyökér-alkalmazás (és vele kaszkádban minden
  # Application), utána az Argo CD (a modul 3 perces várakozásával)
  depends_on = [module.argocd]
}
