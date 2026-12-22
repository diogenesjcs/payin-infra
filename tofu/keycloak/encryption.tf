# Estado local criptografado (spec 003, research R8). O caminho do estado vem do scripts/tofu.sh
# (-backend-config=path=~/.payin/tofu/<módulo>/terraform.tfstate), e a frase de
# ~/.payin/secrets/tofu-state-passphrase, por TF_VAR_state_passphrase.
variable "state_passphrase" {
  type      = string
  sensitive = true
}

terraform {
  backend "local" {}

  encryption {
    key_provider "pbkdf2" "state" {
      passphrase = var.state_passphrase
    }
    method "aes_gcm" "state" {
      keys = key_provider.pbkdf2.state
    }
    state {
      method   = method.aes_gcm.state
      enforced = true
    }
    plan {
      method   = method.aes_gcm.state
      enforced = true
    }
  }
}
