#!/usr/bin/env bash
# task doctor: diz se a estação está pronta. Somente leitura, sem rede.
# Contrato: specs/001-workstation/contracts/cli.md
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
cd "$REPO_ROOT"
export MISE_OFFLINE=1
export PATH="$HOME/.local/bin:$PATH"

have() { command -v "$1" >/dev/null 2>&1; }

check_config() {
  section "config"
  local expected found
  expected="$(sed -n 's/^MISE_VERSION="\(.*\)"$/\1/p' scripts/bootstrap.sh)"
  found="$(mise --version 2>/dev/null | awk '{print $1}')"
  if [ -n "$found" ] && [ "$found" = "$expected" ]; then
    ok "mise" "$found"
  else
    fail "mise" "encontrado=${found:-ausente} esperado=$expected"
  fi

  if grep -qF 'mise activate bash' "$HOME/.bashrc" 2>/dev/null; then
    ok "ativação no ~/.bashrc" "presente"
  else
    fail "ativação no ~/.bashrc" "ausente (rode task tools)"
  fi

  local f="$HOME/.claude/settings.json" val=""
  if [ -f "$f" ] && have jq; then val="$(jq -r '.env.DISABLE_AUTOUPDATER // empty' "$f" 2>/dev/null)"; fi
  if [ "$val" = "1" ]; then
    ok "claude sem auto-update" "DISABLE_AUTOUPDATER=1"
  else
    fail "claude sem auto-update" "encontrado=${val:-ausente} esperado=1"
  fi
}

main() {
  check_config
  summary
}

main "$@"
