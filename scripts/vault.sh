#!/usr/bin/env bash
# task vault:init: inicializa o OpenBao uma única vez (spec 003, FR-006; research R7).
# Grava a chave de abertura (uma parte) e o token raiz em ~/.payin/secrets (600), sem mostrá-los.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/openbao.sh
source "$REPO_ROOT/scripts/lib/openbao.sh"

cmd_init() {
  section "OpenBao"
  local st resp
  st="$(bao_seal_status)" || die "OpenBao não responde em $BAO_URL — rode task up:corp"

  if [ "$(jq -r .initialized <<<"$st")" = true ]; then
    ok "inicialização" "já inicializado; nada a fazer"
    summary
    return
  fi
  if [ -e "$BAO_UNSEAL_KEY_FILE" ] || [ -e "$BAO_ROOT_TOKEN_FILE" ]; then
    fail "inicialização" "cofre novo, mas já existe chave ou token em $SECRETS_DIR (de um volume antigo?)"
    printf 'Mova os arquivos openbao-* para fora de %s, ou use task down:purge.\n' "$SECRETS_DIR"
    summary || true
    exit 1
  fi

  resp="$(curl -sS --fail --max-time 30 -X PUT --data '{"secret_shares":1,"secret_threshold":1}' "$BAO_URL/v1/sys/init")" \
    || die "a inicialização falhou"
  (
    umask 077
    set -o noclobber
    jq -j '.keys[0]' <<<"$resp" > "$BAO_UNSEAL_KEY_FILE"
    jq -j '.root_token' <<<"$resp" > "$BAO_ROOT_TOKEN_FILE"
  )
  unset resp
  ok "inicialização" "chave e token em $SECRETS_DIR (600)"

  if bao_unseal; then ok "abertura" "aberto"; else fail "abertura" "a chave não abriu o cofre"; fi
  summary
}

case "${1:-}" in
  init) cmd_init ;;
  *) die "uso: $0 init" ;;
esac
