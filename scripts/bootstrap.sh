#!/usr/bin/env bash
# task tools: instala o mise fixado e todas as ferramentas do mise.toml.
# Contrato: specs/001-workstation/contracts/cli.md. Idempotente, sem sudo.
set -euo pipefail

# Versão fixada do mise (ADR-0036). O task doctor lê este valor.
MISE_VERSION="2026.12.14"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
export PATH="$HOME/.local/bin:$PATH"

[ "$(id -u)" -ne 0 ] || die "rode como usuário comum, não como root"
command -v curl >/dev/null 2>&1 || die "curl não encontrado"

install_mise() {
  local current=""
  if command -v mise >/dev/null 2>&1; then
    current="$(mise --version 2>/dev/null | awk '{print $1}')"
  fi
  if [ "$current" = "$MISE_VERSION" ]; then
    step "mise $MISE_VERSION já instalado"
    return
  fi
  step "instalando mise $MISE_VERSION (encontrado: ${current:-nenhum})"
  curl -fsSL https://mise.run | MISE_VERSION="v$MISE_VERSION" MISE_QUIET=1 sh
}

main() {
  install_mise
  step "pronto"
}

main "$@"
