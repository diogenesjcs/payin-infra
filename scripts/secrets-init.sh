#!/usr/bin/env bash
# task secrets:init: cria os segredos do bootstrap em ~/.payin/secrets/, sem sobrescrever.
# Contrato: specs/002-corp-edge/contracts/cli.md. Nunca imprime valores.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"

command -v openssl >/dev/null 2>&1 || die "openssl não encontrado"
[ -f "$SECRETS_LIST" ] || die "lista de segredos ausente: $SECRETS_LIST"

# 40 caracteres alfanuméricos (research R1).
gen_secret() {
  local v=""
  while [ "${#v}" -lt 40 ]; do
    v="$v$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9')"
  done
  printf '%s' "${v:0:40}"
}

section "pasta"
if [ -d "$SECRETS_DIR" ]; then
  mode="$(stat -c %a "$SECRETS_DIR")"
  if [ "$mode" = "700" ]; then
    ok "$SECRETS_DIR" "permissão 700"
  else
    chmod 700 "$SECRETS_DIR"
    ok "$SECRETS_DIR" "permissão corrigida de $mode para 700"
  fi
else
  mkdir -p "$PAYIN_HOME"
  (umask 077 && mkdir "$SECRETS_DIR")
  ok "$SECRETS_DIR" "criada (700)"
fi

section "segredos"
while IFS= read -r name; do
  f="$SECRETS_DIR/$name"
  if [ -e "$f" ]; then
    mode="$(stat -c %a "$f")"
    note="existente"
    if [ "$mode" != "600" ]; then
      chmod 600 "$f"
      note="existente; permissão corrigida de $mode para 600"
    fi
    if [ -s "$f" ]; then
      ok "$name" "$note"
    else
      fail "$name" "arquivo vazio; não foi preenchido (apague-o para gerar um novo)"
    fi
  else
    (umask 077 && set -o noclobber && gen_secret > "$f")
    ok "$name" "criado (600)"
  fi
done < <(secret_names)

summary
