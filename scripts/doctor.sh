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

# Binário que cada chave do mise.toml instala, quando difere da chave.
bin_for() {
  case "$1" in
    opentofu) echo tofu ;;
    openbao) echo bao ;;
    github-cli) echo gh ;;
    pipx:*spec-kit*) echo specify ;;
    *) echo "$1" ;;
  esac
}

label_for() {
  case "$1" in
    pipx:*spec-kit*) echo specify ;;
    *) echo "$1" ;;
  esac
}

check_versions() {
  section "versões"
  # Esperado: só o mise.toml versionado, sem sobreposições locais.
  # Efetivo: o que o mise ativa de fato neste diretório.
  local json expected
  if ! have jq || ! json="$(mise ls --current --json 2>/dev/null)" \
    || ! expected="$(MISE_IGNORED_CONFIG_PATHS="$REPO_ROOT/mise.local.toml:$REPO_ROOT/.mise.local.toml" \
         mise ls --current --json 2>/dev/null)"; then
    fail "versões" "não foi possível ler o mise (mise e jq instalados? rode task tools)"
    return
  fi
  local key requested version installed bin label resolved expected_path
  while IFS=$'\t' read -r key requested version installed; do
    bin="$(bin_for "$key")"
    label="$(label_for "$key")"
    if [ "$installed" != "true" ] || [ "$version" != "$requested" ]; then
      fail "$label" "encontrado=${version:-ausente} esperado=$requested (sobreposição local ou falta rodar task tools)"
      continue
    fi
    resolved="$(command -v "$bin" 2>/dev/null || true)"
    expected_path="$(mise which "$bin" 2>/dev/null || true)"
    if [ -z "$resolved" ] || [ "$resolved" != "$expected_path" ]; then
      fail "$label" "encontrado=${resolved:-fora do PATH} esperado=$expected_path (shell sem 'mise activate'?)"
      continue
    fi
    ok "$label" "$version"
  done < <(jq -rn --argjson e "$expected" --argjson a "$json" '$e | to_entries[]
      | .key as $k | ($a[$k][0] // {}) as $v
      | [$k, (.value[0].requested_version // ""), ($v.version // ""), (($v.installed // false) | tostring)] | @tsv')

  # Spec Kit e Claude Code: confere também a versão que o binário informa (FR-006).
  local want got
  want="$(printf '%s' "$expected" | jq -r 'to_entries[] | select(.key|test("spec-kit")) | .value[0].requested_version' | sed 's/^v//')"
  got="$(specify version 2>/dev/null | sed -n 's/.*CLI Version[[:space:]]*\([0-9][0-9.]*\).*/\1/p')"
  if [ -n "$got" ] && [ "$got" = "$want" ]; then ok "specify (executado)" "$got"; else fail "specify (executado)" "encontrado=${got:-sem resposta} esperado=$want"; fi
  want="$(printf '%s' "$expected" | jq -r '.claude[0].requested_version // empty')"
  got="$(claude --version 2>/dev/null | awk '{print $1}')"
  if [ -n "$got" ] && [ "$got" = "$want" ]; then ok "claude (executado)" "$got"; else fail "claude (executado)" "encontrado=${got:-sem resposta} esperado=$want"; fi
}

check_memory() {
  section "memória"
  local min=23 req="${DOCTOR_MIN_MEM_GB:-}"
  # Só endurece (FR-017): vale o maior entre 23 e o valor pedido.
  if [[ "$req" =~ ^[0-9]+$ ]] && [ "$req" -gt "$min" ]; then min="$req"; fi
  local kb gib
  kb="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
  gib="$(awk -v kb="$kb" 'BEGIN {printf "%.1f", kb / 1048576}')"
  if awk -v g="$gib" -v m="$min" 'BEGIN {exit !(g >= m)}'; then
    ok "memória total" "$gib GiB (mínimo $min, sem swap)"
  else
    fail "memória total" "encontrado=$gib GiB esperado=>= $min GiB"
  fi
}

NETSTAT=/mnt/c/Windows/System32/netstat.exe

# Converte a saída do netstat.exe em "porta pid" das portas em escuta. Usa o endereço
# remoto ":0", que independe do idioma do Windows (que traduz LISTENING).
parse_netstat() {
  tr -d '\r' | awk '$1 ~ /^TCP/ && $3 ~ /:0$/ { n = split($2, a, ":"); print a[n], $NF }'
}

check_ports() {
  section "portas"
  local ports="${DOCTOR_PORTS:-80 443 2222 6443 8443} ${DOCTOR_EXTRA_PORTS:-}"
  local raw="" win="" win_ok=0 distro
  if [ -x "$NETSTAT" ] && raw="$({ "$NETSTAT" -ano -p TCP && "$NETSTAT" -ano -p TCPv6; } 2>/dev/null)"; then
    win_ok=1
    win="$(parse_netstat <<<"$raw")"
    ok "interop do Windows" "netstat.exe disponível"
  else
    fail "interop do Windows" "netstat.exe indisponível; portas do Windows não verificadas"
  fi
  distro="$(ss -ltnH 2>/dev/null | awk '{ n = split($4, a, ":"); print a[n] }')"

  local p busy pid sides
  sides="distro"; [ "$win_ok" -eq 1 ] && sides="windows, distro"
  for p in $ports; do
    busy=""
    if grep -qx "$p" <<<"$distro"; then busy="distro"; fi
    if [ "$win_ok" -eq 1 ]; then
      pid="$(awk -v p="$p" '$1 == p { print $2; exit }' <<<"$win")"
      if [ -n "$pid" ]; then busy="${busy:+$busy, }windows, PID $pid"; fi
    fi
    if [ -z "$busy" ]; then ok "porta $p" "livre ($sides)"; else fail "porta $p" "ocupada ($busy)"; fi
  done
}

check_docker() {
  section "docker"
  local out
  if ! have docker; then
    fail "docker" "comando docker ausente (integração do Docker Desktop ligada para esta distro?)"
    return
  fi
  if out="$(timeout 10 docker info --format '{{.ServerVersion}}' 2>&1)" && [ -n "$out" ]; then
    ok "docker" "$out"
  else
    fail "docker" "sem resposta: $(grep -m1 . <<<"$out")"
  fi
}

main() {
  check_config
  check_versions
  check_memory
  check_ports
  check_docker
  summary
}

main "$@"
