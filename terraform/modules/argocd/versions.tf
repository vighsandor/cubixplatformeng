terraform {
  required_version = ">= 1.7"

  required_providers {
    azuread = {
      source = "hashicorp/azuread"
    }
    helm = {
      source = "hashicorp/helm"
    }
    time = {
      source = "hashicorp/time"
    }
  }
}
