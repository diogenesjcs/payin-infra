# Keycloak do plano corporativo (ADR-0011; spec 003, FR-010, research R11).
locals {
  secrets = pathexpand("~/.payin/secrets")
  users   = { for u in yamldecode(file("${path.module}/../../config/corp-users.yaml")).users : u.username => u }
  groups  = ["payin-devs", "payin-oncall", "platform-admins"]

  # Clients OIDC do realm corp e seus endereços de retorno (convenções §1).
  clients = {
    gitlab  = ["https://gitlab.localtest.me/users/auth/openid_connect/callback"]
    openbao = ["https://vault.localtest.me/ui/vault/auth/oidc/oidc/callback", "http://localhost:8250/oidc/callback"]
    argocd  = ["https://argocd.localtest.me/auth/callback"]
    signoz  = ["https://signoz.localtest.me/oauth2/callback"] # login no Gateway (spec 006, R5)
    grafana = ["https://insights.localtest.me/login/generic_oauth"]
  }

  api_scopes = {
    "payments:write" = "Criar pagamentos"
    "payments:read"  = "Consultar pagamentos"
    "refunds:write"  = "Criar reembolsos"
    "hello:read"     = "Consultar o hello-kotlin"
    "platform:ping"  = "Chamar o /v1/ping do esqueleto de serviço"
  }
}

provider "keycloak" {
  url       = "https://sso.localtest.me"
  realm     = "master"
  client_id = "admin-cli"
  username  = "admin"
  password  = trimspace(file("${local.secrets}/keycloak-admin-password"))
}

# --- realm corp: pessoas e SSO das ferramentas

resource "keycloak_realm" "corp" {
  realm        = "corp"
  enabled      = true
  display_name = "payin corp"
}

resource "keycloak_group" "corp" {
  for_each = toset(local.groups)
  realm_id = keycloak_realm.corp.id
  name     = each.key
}

resource "keycloak_user" "test" {
  for_each       = local.users
  realm_id       = keycloak_realm.corp.id
  username       = each.key
  email          = each.value.email
  email_verified = true
  first_name     = each.value.first_name
  last_name      = each.value.last_name
  enabled        = true

  initial_password {
    value     = sensitive(trimspace(file("${local.secrets}/keycloak-${each.key}-password")))
    temporary = false
  }
}

resource "keycloak_user_groups" "test" {
  for_each   = local.users
  realm_id   = keycloak_realm.corp.id
  user_id    = keycloak_user.test[each.key].id
  group_ids  = [for g in each.value.groups : keycloak_group.corp[g].id]
  exhaustive = true
}

# Grupos do usuário no token (claim "groups", nomes sem caminho).
resource "keycloak_openid_client_scope" "groups" {
  realm_id               = keycloak_realm.corp.id
  name                   = "groups"
  description            = "Grupos do usuário"
  include_in_token_scope = true
}

resource "keycloak_openid_group_membership_protocol_mapper" "groups" {
  realm_id            = keycloak_realm.corp.id
  client_scope_id     = keycloak_openid_client_scope.groups.id
  name                = "groups"
  claim_name          = "groups"
  full_path           = false
  add_to_id_token     = true
  add_to_access_token = true
  add_to_userinfo     = true
}

resource "keycloak_openid_client" "corp" {
  for_each              = local.clients
  realm_id              = keycloak_realm.corp.id
  client_id             = each.key
  name                  = each.key
  enabled               = true
  access_type           = "CONFIDENTIAL"
  standard_flow_enabled = true
  client_secret         = sensitive(trimspace(file("${local.secrets}/oidc-${each.key}-client-secret")))
  valid_redirect_uris   = each.value
}

resource "keycloak_client_scope_assignments" "corp" {
  for_each  = local.clients
  realm_id  = keycloak_realm.corp.id
  client_id = keycloak_openid_client.corp[each.key].id
  default_scopes = [
    "acr", "basic", "email", "profile", "roles", "web-origins",
    keycloak_openid_client_scope.groups.name,
  ]
  optional_scopes = ["offline_access"]
}

# --- realm payin: clientes da API e service accounts (clients chegam com os serviços, F4)

resource "keycloak_realm" "payin" {
  realm        = "payin"
  enabled      = true
  display_name = "payin API"
}

resource "keycloak_openid_client_scope" "api" {
  for_each               = local.api_scopes
  realm_id               = keycloak_realm.payin.id
  name                   = each.key
  description            = each.value
  include_in_token_scope = true
}

# --- Apicurio Registry (spec 005, research R5): interface pública com PKCE e API só bearer.
locals {
  apicurio_hosts = ["https://schemas.dev.localtest.me", "https://schemas.hml.localtest.me"]
}

resource "keycloak_openid_client" "apicurio_ui" {
  realm_id                        = keycloak_realm.corp.id
  client_id                       = "apicurio-ui"
  name                            = "apicurio-ui"
  enabled                         = true
  access_type                     = "PUBLIC"
  standard_flow_enabled           = true
  pkce_code_challenge_method      = "S256"
  valid_redirect_uris             = [for h in local.apicurio_hosts : "${h}/*"]
  valid_post_logout_redirect_uris = [for h in local.apicurio_hosts : "${h}/*"]
  web_origins                     = local.apicurio_hosts
}

resource "keycloak_openid_client" "apicurio_api" {
  realm_id    = keycloak_realm.corp.id
  client_id   = "apicurio-api"
  name        = "apicurio-api"
  enabled     = true
  access_type = "BEARER-ONLY"
}

resource "keycloak_openid_audience_protocol_mapper" "apicurio_ui" {
  realm_id                 = keycloak_realm.corp.id
  client_id                = keycloak_openid_client.apicurio_ui.id
  name                     = "audience-apicurio-api"
  included_client_audience = keycloak_openid_client.apicurio_api.client_id
  add_to_access_token      = true
  add_to_id_token          = false
}

resource "keycloak_client_scope_assignments" "apicurio_ui" {
  realm_id  = keycloak_realm.corp.id
  client_id = keycloak_openid_client.apicurio_ui.id
  default_scopes = [
    "acr", "basic", "email", "profile", "roles", "web-origins",
    keycloak_openid_client_scope.groups.name,
  ]
  optional_scopes = ["offline_access"]
}

# Contas de serviço do Apicurio (client credentials): a prova escreve schemas como payin-devs; o Job
# da regra global administra como platform-admins. OIDC e auth Kubernetes não convivem na 3.4.
locals {
  apicurio_service_clients = {
    probe    = "payin-devs"
    platform = "platform-admins"
  }
}

resource "keycloak_openid_client" "apicurio_service" {
  for_each                 = local.apicurio_service_clients
  realm_id                 = keycloak_realm.corp.id
  client_id                = "apicurio-${each.key}"
  name                     = "apicurio-${each.key}"
  enabled                  = true
  access_type              = "CONFIDENTIAL"
  standard_flow_enabled    = false
  service_accounts_enabled = true
  client_secret            = sensitive(trimspace(file("${local.secrets}/oidc-apicurio-${each.key}-client-secret")))
}

resource "keycloak_openid_audience_protocol_mapper" "apicurio_service" {
  for_each                 = local.apicurio_service_clients
  realm_id                 = keycloak_realm.corp.id
  client_id                = keycloak_openid_client.apicurio_service[each.key].id
  name                     = "audience-apicurio-api"
  included_client_audience = keycloak_openid_client.apicurio_api.client_id
  add_to_access_token      = true
  add_to_id_token          = false
}

resource "keycloak_client_scope_assignments" "apicurio_service" {
  for_each        = local.apicurio_service_clients
  realm_id        = keycloak_realm.corp.id
  client_id       = keycloak_openid_client.apicurio_service[each.key].id
  default_scopes  = ["acr", "basic", "profile", "roles", keycloak_openid_client_scope.groups.name]
  optional_scopes = []
}

resource "keycloak_user_groups" "apicurio_service" {
  for_each  = local.apicurio_service_clients
  realm_id  = keycloak_realm.corp.id
  user_id   = keycloak_openid_client.apicurio_service[each.key].service_account_user_id
  group_ids = [keycloak_group.corp[each.value].id]
}

# --- Client de demonstração da API (spec 008, FR-005): client credentials, escopos só quando pedidos.
resource "keycloak_openid_client" "golden_demo" {
  realm_id                 = keycloak_realm.payin.id
  client_id                = "golden-demo"
  name                     = "golden-demo"
  enabled                  = true
  access_type              = "CONFIDENTIAL"
  standard_flow_enabled    = false
  service_accounts_enabled = true
  access_token_lifespan    = 300
  client_secret            = sensitive(trimspace(file("${local.secrets}/oidc-golden-demo-client-secret")))
}

resource "keycloak_client_scope_assignments" "golden_demo" {
  realm_id        = keycloak_realm.payin.id
  client_id       = keycloak_openid_client.golden_demo.id
  default_scopes  = ["acr", "basic", "roles"]
  optional_scopes = [for s in ["hello:read", "platform:ping"] : keycloak_openid_client_scope.api[s].name]
}
