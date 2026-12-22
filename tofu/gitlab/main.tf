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

resource "gitlab_project" "platform" {
  for_each         = local.platform_projects
  name             = each.key
  path             = each.key
  namespace_id     = gitlab_group.sub["platform"].id
  visibility_level = "internal"
  default_branch   = "main"

  # O gitops volta do payin-gitops quando ele existe (FR-012); os outros nascem com README.
  initialize_with_readme = each.key == "gitops" && local.gitops_github != "" ? null : true
  import_url             = each.key == "gitops" && local.gitops_github != "" ? "https://${local.gitops_github}" : null

  # ADR-0027: merge por MR com squash. Pipeline obrigatório: ligado pelo bloco que trouxer o pipeline.
  merge_method                          = "merge"
  squash_option                         = "always"
  only_allow_merge_if_pipeline_succeeds = false
  remove_source_branch_after_merge      = true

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

# --- Espelho do gitops no GitHub (spec 004, FR-011, FR-012; research R9)

variable "github_owner" {
  description = "Dono do payin-gitops no GitHub quando o repositório existe (o tofu.sh confere); vazio desliga espelho e import"
  type        = string
  default     = ""
}

variable "github_host_keys" {
  description = "Chaves SSH do github.com (api.github.com/meta), lidas pelo tofu.sh"
  type        = list(string)
  default     = []
}

locals {
  gitops_github = var.github_owner == "" ? "" : "github.com/${var.github_owner}/payin-gitops.git"
}

# Só ramos protegidos (a main); a chave é gerada pelo GitLab e a parte pública vira deploy key com
# escrita no payin-gitops (scripts/github-mirror.sh).
resource "gitlab_project_push_mirror" "gitops" {
  count                   = local.gitops_github == "" ? 0 : 1
  project                 = gitlab_project.platform["gitops"].id
  url                     = "ssh://git@${local.gitops_github}"
  auth_method             = "ssh_public_key"
  host_keys               = var.github_host_keys
  only_protected_branches = true
  keep_divergent_refs     = false
}

data "gitlab_project_mirror_public_key" "gitops" {
  count      = length(gitlab_project_push_mirror.gitops)
  project_id = gitlab_project.platform["gitops"].id
  mirror_id  = gitlab_project_push_mirror.gitops[0].mirror_id
}

output "gitops_mirror_public_key" {
  description = "Chave pública do espelho, para a deploy key do payin-gitops"
  value       = one(data.gitlab_project_mirror_public_key.gitops[*].public_key)
}
