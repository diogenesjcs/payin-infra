# Golden path (spec 007, research R2, R3 e R5): runner de integração e credenciais de máquina.

# Só jobs com a tag integration: é o único runner privilegiado (ADR-0006).
resource "gitlab_user_runner" "integration" {
  runner_type = "group_type"
  group_id    = gitlab_group.payin.id
  description = "kind payin (integration, DinD privilegiado)"
  tag_list    = ["integration"]
  untagged    = false
}

resource "vault_kv_secret_v2" "runner_integration" {
  mount     = "kv"
  name      = "platform/gitlab-runner/integration-token"
  data_json = jsonencode({ value = gitlab_user_runner.integration.token })
}

# Leitura do registry pelo Argo CD (charts) e pelos ambientes (imagens).
resource "gitlab_group_deploy_token" "registry" {
  group    = gitlab_group.payin.id
  name     = "registry-read"
  username = "registry-read"
  scopes   = ["read_registry"]
}

resource "vault_kv_secret_v2" "registry" {
  for_each = toset(["platform", "dev", "hml"])
  mount    = "kv"
  name     = "${each.key}/registry"
  data_json = jsonencode({
    username = gitlab_group_deploy_token.registry.username
    password = gitlab_group_deploy_token.registry.token
  })
}

# Robô que leva o digest ao gitops: só enxerga esse projeto. Renovado pelo tofu:apply.
resource "gitlab_project_access_token" "gitops_bot" {
  project      = gitlab_project.this["platform/gitops"].id
  name         = "gitops-bot"
  access_level = "developer"
  scopes       = ["api"]
  rotation_configuration = {
    expiration_days    = 180
    rotate_before_days = 30
  }
}

resource "gitlab_group_variable" "gitops_token" {
  group       = gitlab_group.sub["services"].id
  key         = "GITOPS_TOKEN"
  value       = gitlab_project_access_token.gitops_bot.token
  description = "Robô do gitops (spec 007, FR-011)"
  protected   = true
  masked      = true
  raw         = true
}

# Jobs dos outros projetos do grupo clonam ci-templates e leem pacotes com o CI_JOB_TOKEN. O gitops fica
# de fora: só o robô escreve lá.
resource "gitlab_project_job_token_scopes" "shared" {
  for_each           = { for k, p in local.projects : k => p if k != "platform/gitops" && !startswith(k, "services/") }
  project            = gitlab_project.this[each.key].id
  enabled            = true
  target_group_ids   = [gitlab_group.payin.id]
  target_project_ids = []
}
