# GitLab do plano corporativo (ADR-0005, ADR-0027, ADR-0029; spec 003, FR-011, FR-015, FR-016,
# research R5 e R10).
locals {
  secrets   = pathexpand("~/.payin/secrets")
  users     = yamldecode(file("${path.module}/../../config/corp-users.yaml")).users
  admins    = { for u in local.users : u.username => u if contains(u.groups, "platform-admins") }
  subgroups = toset(["platform", "contracts", "libs", "services", "quality"])
  # architecture e platform/infra ficam no GitHub (ADR-0039).
  platform_projects = toset(["gitops", "ci-templates", "charts", "speckit-payin"])
}

provider "gitlab" {
  base_url = "https://gitlab.localtest.me/api/v4"
  token    = trimspace(file("${local.secrets}/gitlab-admin-token"))
}

# Cadastro só pelo SSO; quem tem identidade SSO não entra por senha. O root continua (emergência).
resource "gitlab_application_settings" "this" {
  signup_enabled                                                = false
  disable_password_authentication_for_users_with_sso_identities = true
}

resource "gitlab_group" "payin" {
  name             = "payin"
  path             = "payin"
  description      = "Plataforma payin"
  visibility_level = "internal"

  # main protegida em todos os projetos do grupo: sem push direto nem force push; merge por MR.
  # O push inicial fica liberado: sem ele, nem o README de initialize_with_readme é gravado.
  default_branch_protection_defaults {
    allowed_to_push            = ["no one"]
    allow_force_push           = false
    allowed_to_merge           = ["developer"]
    developer_can_initial_push = true
  }
}

resource "gitlab_group" "sub" {
  for_each         = local.subgroups
  name             = each.key
  path             = each.key
  parent_id        = gitlab_group.payin.id
  visibility_level = "internal"

  default_branch_protection_defaults {
    allowed_to_push            = ["no one"]
    allow_force_push           = false
    allowed_to_merge           = ["developer"]
    developer_can_initial_push = true
  }
}

resource "gitlab_project" "platform" {
  for_each               = local.platform_projects
  name                   = each.key
  path                   = each.key
  namespace_id           = gitlab_group.sub["platform"].id
  visibility_level       = "internal"
  initialize_with_readme = true
  default_branch         = "main"

  # ADR-0027: merge por MR com squash. Pipeline obrigatório: ligado pelo bloco que trouxer o pipeline.
  merge_method                          = "merge"
  squash_option                         = "always"
  only_allow_merge_if_pipeline_succeeds = false
  remove_source_branch_after_merge      = true
}

# Administradores: membros de platform-admins, pré-criados e ligados ao SSO pelo e-mail (research R5).
resource "gitlab_user" "admin" {
  for_each              = local.admins
  name                  = "${each.value.first_name} ${each.value.last_name}"
  username              = each.key
  email                 = each.value.email
  is_admin              = true
  skip_confirmation     = true
  force_random_password = true
}

# --- Cluster local (spec 004, research R5 e R8). Credenciais vão direto para o OpenBao.

provider "vault" {
  address          = "https://vault.localtest.me"
  token            = trimspace(file("${local.secrets}/openbao-root-token"))
  skip_child_token = true
}

# Leitura do gitops pelo Argo CD.
resource "gitlab_project_deploy_token" "argocd" {
  project  = gitlab_project.platform["gitops"].id
  name     = "argocd"
  username = "argocd"
  scopes   = ["read_repository"]
}

resource "vault_kv_secret_v2" "argocd_repo" {
  mount = "kv"
  name  = "platform/argocd/repo"
  data_json = jsonencode({
    username = gitlab_project_deploy_token.argocd.username
    password = gitlab_project_deploy_token.argocd.token
  })
}

# Runner da instância com executor Kubernetes (ADR-0006); jobs sem tag também rodam nele.
resource "gitlab_user_runner" "kind" {
  runner_type = "instance_type"
  description = "kind payin (executor kubernetes)"
  tag_list    = ["kubernetes"]
  untagged    = true
}

resource "vault_kv_secret_v2" "runner_token" {
  mount = "kv"
  name  = "platform/gitlab-runner/token"
  data_json = jsonencode({
    value = gitlab_user_runner.kind.token
  })
}
