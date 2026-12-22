# Repositório espelho do gitops no GitHub (spec 004, research R9). Público: consulta sem credencial.
# Uso: REPO_ROOT definido antes; source scripts/lib/github.sh
GITOPS_GITHUB_REPO="payin-gitops"

# Dono do repositório deste projeto no GitHub (o espelho fica na mesma conta).
github_owner() {
  git -C "$REPO_ROOT" remote get-url origin | sed -E 's#.*github\.com[:/]([^/]+)/.*#\1#'
}

# 0 se o payin-gitops existe, 1 se não existe, 2 se o GitHub não respondeu.
github_gitops_exists() {
  local code
  code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 \
    "https://github.com/$(github_owner)/$GITOPS_GITHUB_REPO" 2>/dev/null)" || return 2
  case "$code" in
    200) return 0 ;;
    404) return 1 ;;
    *) return 2 ;;
  esac
}
