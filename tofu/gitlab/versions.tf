# Providers fixados na etapa F1.0 (ADR-0036); hashes no .terraform.lock.hcl.
terraform {
  required_version = "1.13.12"

  required_providers {
    gitlab = {
      source  = "gitlabhq/gitlab"
      version = "19.7.0"
    }
    # Grava no OpenBao as credenciais que cria (spec 004, research R5 e R8).
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}
