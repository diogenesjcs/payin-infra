# OpenBao do plano corporativo (ADR-0013; spec 003, FR-013, research R12).
locals {
  secrets = pathexpand("~/.payin/secrets")
  clients = toset(["gitlab", "openbao", "argocd", "signoz", "grafana"])

  # Grupo do realm corp → política do OpenBao.
  group_policies = {
    "platform-admins" = "platform-admin"
    "payin-oncall"    = "oncall"
    "payin-devs"      = "dev"
  }
}

provider "vault" {
  address          = "https://vault.localtest.me"
  token            = trimspace(file("${local.secrets}/openbao-root-token"))
  skip_child_token = true
}

resource "vault_mount" "kv" {
  path        = "kv"
  type        = "kv"
  options     = { version = "2" }
  description = "Segredos: kv/<ambiente>/<serviço>/<segredo>"
}

resource "vault_mount" "transit" {
  path        = "transit"
  type        = "transit"
  description = "Criptografia como serviço"
}

resource "vault_policy" "platform_admin" {
  name   = "platform-admin"
  policy = <<-EOT
    path "*" {
      capabilities = ["create", "read", "update", "patch", "delete", "list", "sudo"]
    }
  EOT
}

resource "vault_policy" "oncall" {
  name   = "oncall"
  policy = <<-EOT
    path "kv/data/dev/*" { capabilities = ["read"] }
    path "kv/metadata/dev/*" { capabilities = ["read", "list"] }
    path "kv/data/hml/*" { capabilities = ["read"] }
    path "kv/metadata/hml/*" { capabilities = ["read", "list"] }
  EOT
}

resource "vault_policy" "dev" {
  name   = "dev"
  policy = <<-EOT
    path "kv/data/dev/*" { capabilities = ["read"] }
    path "kv/metadata/dev/*" { capabilities = ["read", "list"] }
  EOT
}

# Login OIDC pelo realm corp. O OpenBao alcança o Keycloak pelo alias da borda e confia pela CA local.
resource "vault_jwt_auth_backend" "oidc" {
  path                  = "oidc"
  type                  = "oidc"
  description           = "Login pelo Keycloak (realm corp)"
  oidc_discovery_url    = "https://sso.localtest.me/realms/corp"
  oidc_discovery_ca_pem = file(pathexpand("~/.payin/ca/rootCA.pem"))
  oidc_client_id        = "openbao"
  oidc_client_secret    = sensitive(trimspace(file("${local.secrets}/oidc-openbao-client-secret")))
  default_role          = "default"
}

resource "vault_jwt_auth_backend_role" "default" {
  backend        = vault_jwt_auth_backend.oidc.path
  role_name      = "default"
  role_type      = "oidc"
  user_claim     = "preferred_username"
  groups_claim   = "groups"
  oidc_scopes    = ["openid", "profile", "email"]
  token_policies = ["default"]
  token_ttl      = 3600
  allowed_redirect_uris = [
    "https://vault.localtest.me/ui/vault/auth/oidc/oidc/callback",
    "http://localhost:8250/oidc/callback",
  ]
}

resource "vault_identity_group" "corp" {
  for_each = local.group_policies
  name     = each.key
  type     = "external"
  policies = [each.value]
}

resource "vault_identity_group_alias" "corp" {
  for_each       = local.group_policies
  name           = each.key
  mount_accessor = vault_jwt_auth_backend.oidc.accessor
  canonical_id   = vault_identity_group.corp[each.key].id
}

# Declarado agora; a configuração do cluster vem na F1.3.
resource "vault_auth_backend" "kubernetes" {
  type        = "kubernetes"
  path        = "kubernetes"
  description = "Login das service accounts do cluster (configurado na F1.3)"
}

# Segredos dos clients OIDC, para quem os consumir no cluster (External Secrets, F1.3 em diante).
resource "vault_kv_secret_v2" "oidc" {
  for_each = local.clients
  mount    = vault_mount.kv.path
  name     = "platform/${each.key}/oidc-client-secret"
  data_json = jsonencode({
    value = trimspace(file("${local.secrets}/oidc-${each.key}-client-secret"))
  })
}

# --- Cluster local (spec 004, research R6 e R7)

# CA local para o ClusterIssuer do cert-manager. Risco aceito localmente (plan, Complexity Tracking).
resource "vault_kv_secret_v2" "ca" {
  mount = vault_mount.kv.path
  name  = "platform/ca"
  data_json = jsonencode({
    "tls.crt" = file(pathexpand("~/.payin/ca/rootCA.pem"))
    "tls.key" = file(pathexpand("~/.payin/ca/rootCA-key.pem"))
  })
}

# Leitura por ambiente para o External Secrets; os papéis do auth Kubernetes ficam em tofu/cluster.
resource "vault_policy" "eso" {
  for_each = toset(["platform", "dev", "hml"])
  name     = "eso-${each.key}"
  policy   = <<-EOT
    path "kv/data/${each.key}/*" { capabilities = ["read"] }
    path "kv/metadata/${each.key}/*" { capabilities = ["read", "list"] }
  EOT
}

# Valor inicial do ExternalSecret de exemplo em payin-dev; o teste troca o valor pelo bao.
resource "vault_kv_secret_v2" "exemplo" {
  mount     = vault_mount.kv.path
  name      = "dev/exemplo"
  data_json = jsonencode({ value = "inicial" })

  lifecycle {
    ignore_changes = [data_json]
  }
}
