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

install_tools() {
  cd "$REPO_ROOT"
  mise trust --quiet "$REPO_ROOT/mise.toml"

  # Token do gh, se houver, só para este processo (FR-015). Nunca gravado nem impresso.
  if [ -z "${GITHUB_TOKEN:-}" ] && command -v gh >/dev/null 2>&1; then
    local token
    token="$(gh auth token 2>/dev/null || true)"
    if [ -n "$token" ]; then export GITHUB_TOKEN="$token"; fi
  fi

  step "instalando ferramentas do mise.toml"
  local log
  log="$(mktemp)"
  if ! mise install --yes 2>&1 | tee "$log"; then
    if grep -qiE 'rate limit|API rate|403' "$log"; then
      rm -f "$log"
      die "limite da API do GitHub atingido: rode 'gh auth login' e repita 'task tools'"
    fi
    rm -f "$log"
    die "mise install falhou (veja as mensagens acima)"
  fi
  rm -f "$log"
}

# As ferramentas valem em qualquer pasta da distro (spec 007, FR-015): o mise.toml daqui entra como
# configuração global; um mise.toml no repositório em uso prevalece.
link_global() {
  local link="$HOME/.config/mise/conf.d/payin.toml"
  if [ "$(readlink "$link" 2>/dev/null)" = "$REPO_ROOT/mise.toml" ]; then
    step "ferramentas já disponíveis em toda a distro"
    return
  fi
  [ ! -e "$link" ] || [ -L "$link" ] || die "$link existe e não é um link: confira o arquivo antes de continuar"
  mkdir -p "$(dirname "$link")"
  ln -sfn "$REPO_ROOT/mise.toml" "$link"
  step "ferramentas disponíveis em toda a distro ($link)"
}

activate_shell() {
  local rc="$HOME/.bashrc"
  if grep -qF 'mise activate bash' "$rc" 2>/dev/null; then
    step "ativação do mise já está no ~/.bashrc"
    return
  fi
  printf '\n# mise (payin-infra)\neval "$(%s activate bash)"\n' "$HOME/.local/bin/mise" >> "$rc"
  step "ativação do mise acrescentada ao ~/.bashrc (abra um shell novo ou rode: exec bash)"
}

# Desliga a atualização automática do Claude Code (FR-003, research R4).
configure_claude() {
  local f="$HOME/.claude/settings.json"
  mkdir -p "$HOME/.claude"
  [ -s "$f" ] || printf '{}\n' > "$f"
  if [ "$(mise exec -- jq -r '.env.DISABLE_AUTOUPDATER // empty' "$f")" = "1" ]; then
    step "atualização automática do Claude Code já desligada"
    return
  fi
  local tmp
  tmp="$(mktemp)"
  mise exec -- jq '.env = ((.env // {}) + {"DISABLE_AUTOUPDATER": "1"})' "$f" > "$tmp"
  cat "$tmp" > "$f"
  rm -f "$tmp"
  step "atualização automática do Claude Code desligada em ~/.claude/settings.json"
}

main() {
  install_mise
  install_tools
  link_global
  activate_shell
  configure_claude
  step "pronto"
}

main "$@"
