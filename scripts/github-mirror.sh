#!/usr/bin/env bash
# task github:mirror: registra a chave pública do push mirror do gitops como deploy key com
# escrita no payin-gitops do GitHub (spec 004, FR-011; research R9). Usa o login do gh.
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
GITOPS="payin%2Fplatform%2Fgitops"
KEY_TITLE="gitlab-mirror (payin/platform/gitops)"

gitlab() {
  local path="$1"; shift
  curl -sS --fail --max-time 10 -H @<(printf 'PRIVATE-TOKEN: %s' "$(cat "$SECRETS_DIR/gitlab-admin-token")") "$@" "$GITLAB_API$path"
}

section "espelho do gitops"
owner="$(github_owner)"
repo="$owner/$GITOPS_GITHUB_REPO"
rc=0; github_gitops_exists || rc=$?
case "$rc" in
  0) ok "$repo" "existe" ;;
  1) fail "$repo" "não existe no GitHub"; summary || true; exit 1 ;;
  *) fail "$repo" "GitHub não respondeu"; summary || true; exit 1 ;;
esac

mirror="$(gitlab "/projects/$GITOPS/remote_mirrors" | jq -r --arg r "github.com/$repo" \
  '[.[] | select(.url | contains($r))][0].id // empty')"
[ -n "$mirror" ] || { fail "push mirror" "não existe no gitops — rode task tofu:apply"; summary || true; exit 1; }
key="$(gitlab "/projects/$GITOPS/remote_mirrors/$mirror/public_key" | jq -r .public_key)"
ok "push mirror" "id $mirror, chave $(cut -d' ' -f1 <<<"$key")"

# Compara pelo material da chave (o GitHub não devolve o comentário).
material="$(cut -d' ' -f1,2 <<<"$key")"
if gh api "repos/$repo/keys" \
    | jq -e --arg k "$material" '.[] | select(.key == $k and .read_only == false)' >/dev/null; then
  ok "deploy key" "já registrada com escrita"
else
  tmp="$(mktemp)"
  printf '%s\n' "$key" > "$tmp"
  gh repo deploy-key add "$tmp" -R "$repo" --allow-write --title "$KEY_TITLE" >/dev/null
  rm -f "$tmp"
  ok "deploy key" "registrada com escrita"
fi

# Chaves de espelhos anteriores (o GitLab gera outra a cada criação do espelho, como depois de um
# down:purge) não servem mais e não devem continuar com escrita.
stale="$(gh api "repos/$repo/keys" | jq -r --arg t "$KEY_TITLE" --arg k "$material" \
  '.[] | select(.title == $t and .key != $k) | .id')"
for id in $stale; do
  gh api -X DELETE "repos/$repo/keys/$id" >/dev/null
  ok "deploy key antiga" "id $id removida"
done

# Dispara a primeira sincronização (as seguintes acontecem a cada push na main).
gitlab "/projects/$GITOPS/remote_mirrors/$mirror/sync" -X POST >/dev/null 2>&1 || true
ok "sincronização" "pedida"
summary
