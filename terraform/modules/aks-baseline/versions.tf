terraform {
  required_version = ">= 1.7"

  required_providers {
    github = {
      source = "integrations/github"
    }
    helm = {
      source = "hashicorp/helm"
    }
  }
}
