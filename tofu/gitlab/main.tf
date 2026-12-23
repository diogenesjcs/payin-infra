# GitLab do plano corporativo (ADR-0005, ADR-0027, ADR-0029; spec 003, FR-011, FR-015, FR-016,
# research R5 e R10).
locals {
  secrets   = pathexpand("~/.payin/secrets")
  users     = yamldecode(file("${path.module}/../../config/corp-users.yaml")).users
  admins    = { for u in local.users : u.username => u if contains(u.groups, "platform-admins") }
  subgroups = toset(["platform", "contracts", "libs", "services", "quality"])
  # architecture e platform/infra ficam no GitHub (ADR-0039).
  projects = { for p in yamldecode(file("${path.module}/../../config/projects.yaml")).projects : p.path => p }
  # Projetos cujo espelho existe no GitHub: voltam de lá depois de um purge e recebem push mirror.
  mirrored = { for k, p in local.projects : k => "github.com/${var.github_owner}/${p.github}.git" if contains(var.github_repos, p.github) }
}

provider "gitlab" {
  base_url = "https://gitlab.localtest.me/api/v4"
  token    = trimspace(file("${local.secrets}/gitlab-admin-token"))
}

# Cadastro só pelo SSO; quem tem identidade SSO não entra por senha. O root continua (emergência).
resource "gitlab_application_settings" "this" {
  signup_enabled                                                = false
  disable_password_authentication_for_users_with_sso_identities = true
  # Import por URL: o gitops volta do payin-gitops depois de um purge (spec 004, FR-012).
  import_sources = ["git"]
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

resource "gitlab_project" "this" {
  for_each         = local.projects
  name             = basename(each.key)
  path             = basename(each.key)
  namespace_id     = gitlab_group.sub[dirname(each.key)].id
  visibility_level = "internal"
  default_branch   = "main"

  # Volta do espelho quando ele existe (spec 004, FR-012); os outros nascem com README.
  initialize_with_readme = contains(keys(local.mirrored), each.key) ? null : true
  import_url             = contains(keys(local.mirrored), each.key) ? "https://${local.mirrored[each.key]}" : null

  # ADR-0027: merge por MR com squash. Num projeto sem pipeline, exigi-lo bloquearia todos os MRs.
  merge_method                          = "merge"
  squash_option                         = "always"
  only_allow_merge_if_pipeline_succeeds = each.value.pipeline
  remove_source_branch_after_merge      = true
  package_registry_access_level         = try(each.value.packages, "enabled")

  # O import por URL precisa de import_sources ligado antes da criação.
  depends_on = [gitlab_application_settings.this]

  # Valem só na criação: uma falha ao consultar o GitHub nunca recria um projeto existente.
  lifecycle {
    ignore_changes = [initialize_with_readme, import_url]
  }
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
  project  = gitlab_project.this["platform/gitops"].id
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

# --- Espelhos no GitHub (spec 004, FR-011, FR-012; spec 007, FR-013)

variable "github_owner" {
  description = "Dono dos espelhos no GitHub"
  type        = string
}

variable "github_repos" {
  description = "Espelhos de config/projects.yaml que existem no GitHub (o tofu.sh confere)"
  type        = list(string)
}

variable "github_host_keys" {
  description = "Chaves SSH do github.com (api.github.com/meta), lidas pelo tofu.sh"
  type        = list(string)
}

# Só ramos protegidos (a main); a chave é gerada pelo GitLab e a parte pública vira deploy key com
# escrita no espelho (scripts/github-mirror.sh).
resource "gitlab_project_push_mirror" "this" {
  for_each                = local.mirrored
  project                 = gitlab_project.this[each.key].id
  url                     = "ssh://git@${each.value}"
  auth_method             = "ssh_public_key"
  host_keys               = var.github_host_keys
  only_protected_branches = true
  keep_divergent_refs     = false
}

# Endereços antigos no estado (spec 004): nada é recriado.
moved {
  from = gitlab_project.platform["gitops"]
  to   = gitlab_project.this["platform/gitops"]
}
moved {
  from = gitlab_project.platform["ci-templates"]
  to   = gitlab_project.this["platform/ci-templates"]
}
moved {
  from = gitlab_project.platform["charts"]
  to   = gitlab_project.this["platform/charts"]
}
moved {
  from = gitlab_project.platform["speckit-payin"]
  to   = gitlab_project.this["platform/speckit-payin"]
}
moved {
  from = gitlab_project_push_mirror.gitops[0]
  to   = gitlab_project_push_mirror.this["platform/gitops"]
}
