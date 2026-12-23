# Espelhos no GitHub (spec 004, research R9; spec 007). Públicos: consulta sem credencial.
# Uso: REPO_ROOT definido antes; source scripts/lib/github.sh
PROJECTS_FILE="$REPO_ROOT/config/projects.yaml"

# Dono do repositório deste projeto no GitHub (os espelhos ficam na mesma conta).
github_owner() {
  git -C "$REPO_ROOT" remote get-url origin | sed -E 's#.*github\.com[:/]([^/]+)/.*#\1#'
}

# Linhas "<projeto> <espelho>" de config/projects.yaml (um projeto por linha, em formato compacto).
github_mirror_pairs() {
  sed -nE 's/^ *- \{path: ([^,]+), github: ([^,]+),.*/\1 \2/p' "$PROJECTS_FILE"
}
github_mirror_repos() { github_mirror_pairs | cut -d' ' -f2; }

# 0 se o repositório existe, 1 se não existe, 2 se o GitHub não respondeu.
github_repo_exists() {
  local code
  code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 \
    "https://github.com/$(github_owner)/$1" 2>/dev/null)" || return 2
  case "$code" in
    200) return 0 ;;
    404) return 1 ;;
    *) return 2 ;;
  esac
}
