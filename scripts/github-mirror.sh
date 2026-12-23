#!/usr/bin/env bash
# task github:mirror: registra a chave pública do push mirror de cada projeto como deploy key com
# escrita no seu espelho do GitHub (spec 004, FR-011; spec 007). Usa o login do gh. Projeto cujo
# espelho não existe é pulado: criar repositório é decisão da pessoa.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/github.sh
source "$REPO_ROOT/scripts/lib/github.sh"
cd "$REPO_ROOT"

GITLAB_API="https://gitlab.localtest.me/api/v4"

gitlab() {
  local path="$1"; shift
  curl -sS --fail --max-time 10 -H @<(printf 'PRIVATE-TOKEN: %s' "$(cat "$SECRETS_DIR/gitlab-admin-token")") "$@" "$GITLAB_API$path"
}

mirror_project() {
  local project="$1" repo="$owner/$2" rc=0 id_path title mirror key material tmp stale id
  id_path="$(jq -rn --arg p "payin/$project" '$p|@uri')"
  title="gitlab-mirror (payin/$project)"
  section "payin/$project"
  github_repo_exists "$2" || rc=$?
  case "$rc" in
    0) ok "$repo" "existe" ;;
    1) ok "$repo" "não existe no GitHub: pulado"; return 0 ;;
    *) fail "$repo" "GitHub não respondeu"; return 0 ;;
  esac

  mirror="$(gitlab "/projects/$id_path/remote_mirrors" | jq -r --arg r "github.com/$repo" \
    '[.[] | select(.url | contains($r))][0].id // empty')"
  [ -n "$mirror" ] || { fail "push mirror" "não existe — rode task tofu:apply"; return 0; }
  key="$(gitlab "/projects/$id_path/remote_mirrors/$mirror/public_key" | jq -r .public_key)"
  ok "push mirror" "id $mirror, chave $(cut -d' ' -f1 <<<"$key")"

  # Compara pelo material da chave (o GitHub não devolve o comentário).
  material="$(cut -d' ' -f1,2 <<<"$key")"
  if gh api "repos/$repo/keys" \
      | jq -e --arg k "$material" '.[] | select(.key == $k and .read_only == false)' >/dev/null; then
    ok "deploy key" "já registrada com escrita"
  else
    tmp="$(mktemp)"
    printf '%s\n' "$key" > "$tmp"
    gh repo deploy-key add "$tmp" -R "$repo" --allow-write --title "$title" >/dev/null
    rm -f "$tmp"
    ok "deploy key" "registrada com escrita"
  fi

  # Chaves de espelhos anteriores (o GitLab gera outra a cada criação do espelho, como depois de um
  # down:purge) não servem mais e não devem continuar com escrita.
  stale="$(gh api "repos/$repo/keys" | jq -r --arg t "$title" --arg k "$material" \
    '.[] | select(.title == $t and .key != $k) | .id')"
  for id in $stale; do
    gh api -X DELETE "repos/$repo/keys/$id" >/dev/null
    ok "deploy key antiga" "id $id removida"
  done

  # Dispara a primeira sincronização (as seguintes acontecem a cada push na main).
  gitlab "/projects/$id_path/remote_mirrors/$mirror/sync" -X POST >/dev/null 2>&1 || true
  ok "sincronização" "pedida"
}

owner="$(github_owner)"
while read -r project repo; do
  mirror_project "$project" "$repo" </dev/null
done < <(github_mirror_pairs)
summary
