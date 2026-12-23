# Peças do golden path em uso (spec 007): versões fixadas e acesso aos repositórios de plataforma.
# Uso: REPO_ROOT, paths.sh e openbao.sh carregados antes; source scripts/lib/golden.sh
CI_TEMPLATES_REF="v1.0.4"
PRESET_REF="v1.0.0"
SERVICE_BASE_VERSION="1.0.0"
CHARTS_REGISTRY="registry.localtest.me/payin/platform/charts"
GITLAB_URL="https://gitlab.localtest.me"

# API do GitLab; o token vai por arquivo, nunca por argumento. Uso: gitlab_api <caminho> [opções do curl]
gitlab_api() {
  local path="$1"; shift
  curl -sS --fail --max-time 30 -H @<(printf 'PRIVATE-TOKEN: %s' "$(cat "$SECRETS_DIR/gitlab-admin-token")") "$@" "$GITLAB_URL/api/v4$path"
}

# Campos de um segredo do OpenBao, em JSON. Uso: bao_get platform/registry
bao_get() {
  curl -sS --fail --max-time 10 -H @<(printf 'X-Vault-Token: %s' "$(cat "$BAO_ROOT_TOKEN_FILE")") "$BAO_URL/v1/kv/data/$1" | jq .data.data
}

# Conteúdo de um projeto de plataforma numa versão, sem histórico. Uso: platform_checkout charts v1.0.0 <pasta>
platform_checkout() {
  mkdir -p "$3"
  gitlab_api "/projects/payin%2Fplatform%2F$1/repository/archive.tar.gz?sha=$2" | tar -xz --strip-components=1 -C "$3"
}
KOTLIN_COMMONS_VERSION="0.1.1"

# git autenticado no GitLab pelo token em arquivo; nada fica na URL nem na configuração. Uso: git_lab push ...
git_lab() {
  GIT_TERMINAL_PROMPT=0 GIT_ASKPASS="$REPO_ROOT/scripts/lib/git-askpass.sh" git "$@"
}
