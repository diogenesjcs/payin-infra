# Providers fixados na etapa F1.0 (ADR-0036); hashes no .terraform.lock.hcl.
# OpenBao não publica provider próprio; o hashicorp/vault fala a mesma API.
terraform {
  required_version = "1.13.12"

  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.9.1"
    }
  }
}
