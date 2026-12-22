# Providers fixados na etapa F1.0 (ADR-0036); hashes no .terraform.lock.hcl.
# Configura o OpenBao (hashicorp/vault, mesma API) para o cluster atual (spec 004, research R6).
terraform {
  required_version = "1.13.12"

  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}
