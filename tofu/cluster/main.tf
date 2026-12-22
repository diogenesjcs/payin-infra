# Auth Kubernetes do OpenBao ligado ao cluster atual (ADR-0013; spec 004, research R6).
# Aplicado por scripts/cluster.sh depois de cada criação: a CA do cluster muda a cada kind create.
variable "kubernetes_ca_pem" {
  description = "CA da API do cluster (pública), lida do kubeconfig pelo cluster.sh"
  type        = string
}

locals {
  secrets = pathexpand("~/.payin/secrets")
}

provider "vault" {
  address          = "https://vault.localtest.me"
  token            = trimspace(file("${local.secrets}/openbao-root-token"))
  skip_child_token = true
}

# O OpenBao entra na rede Docker do kind e fala com a API pelo nome do control-plane. Sem JWT de
# revisor: cada cliente revisa o próprio token (a SA do External Secrets tem system:auth-delegator).
resource "vault_kubernetes_auth_backend_config" "this" {
  backend                = "kubernetes"
  kubernetes_host        = "https://payin-control-plane:6443"
  kubernetes_ca_cert     = var.kubernetes_ca_pem
  disable_local_ca_jwt   = true
  disable_iss_validation = true
}

# Um papel por ambiente, todos para a SA do External Secrets; os ClusterSecretStores escolhem o
# papel e limitam os namespaces que podem usá-lo.
resource "vault_kubernetes_auth_backend_role" "eso" {
  for_each                         = toset(["platform", "dev", "hml"])
  backend                          = "kubernetes"
  role_name                        = "eso-${each.key}"
  bound_service_account_names      = ["external-secrets"]
  bound_service_account_namespaces = ["external-secrets"]
  token_policies                   = ["eso-${each.key}"]
  token_ttl                        = 3600
}
