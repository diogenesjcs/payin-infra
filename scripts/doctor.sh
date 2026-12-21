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

main() {
  summary
}

main "$@"
