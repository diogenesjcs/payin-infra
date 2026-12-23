#!/usr/bin/env bash
# task up:corp | down: plano corporativo em compose.
# Contrato: specs/002-corp-edge/contracts/cli.md (pré-voo, certificado da borda, compose --wait).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/ports.sh
source "$REPO_ROOT/scripts/lib/ports.sh"
# shellcheck source=lib/compose-env.sh
source "$REPO_ROOT/scripts/lib/compose-env.sh"
# shellcheck source=lib/openbao.sh
source "$REPO_ROOT/scripts/lib/openbao.sh"
# shellcheck source=lib/github.sh
source "$REPO_ROOT/scripts/lib/github.sh"
cd "$REPO_ROOT"

EDGE_PORTS="80 443"
CORP_PORTS="$EDGE_PORTS 2222"
# A primeira subida do GitLab leva minutos (spec 003, research R14).
WAIT_TIMEOUT="${CORP_WAIT_TIMEOUT:-900}"
RENEW_BEFORE=2592000   # 30 dias, em segundos

# Impressão digital da configuração da borda: hash do traefik.yml e inode da pasta de rotas.
edge_config_id() {
  printf '%s-%s' "$(sha256sum edge/traefik.yml | cut -c1-12)" "$(stat -c %i edge/dynamic)"
}

traefik_running() {
  [ -n "$(docker compose ps -q --status running traefik 2>/dev/null)" ]
}

preflight() {
  section "pré-voo"
  if timeout 10 docker info >/dev/null 2>&1; then
    ok "docker" "responde"
  else
    fail "docker" "não responde (Docker Desktop ligado e integrado a esta distro?)"
    summary || true
    exit 1
  fi

  local name f
  while IFS= read -r name; do
    f="$SECRETS_DIR/$name"
    if [ -s "$f" ]; then ok "segredo $name" "presente"; else fail "segredo $name" "ausente — rode task secrets:init"; fi
  done < <(secret_names)

  if [ -f "$CA_CERT" ] && [ -f "$CA_KEY" ]; then ok "CA local" "presente"; else fail "CA local" "ausente — rode task ca:init"; fi

  if traefik_running; then
    ok "portas $CORP_PORTS" "já com o plano deste projeto"
  else
    ports_scan
    local p busy
    for p in $CORP_PORTS; do
      busy="$(port_busy "$p")"
      if [ -z "$busy" ]; then ok "porta $p" "livre"; else fail "porta $p" "ocupada ($busy)"; fi
    done
  fi

  if [ "$OUT_FAILED" -gt 0 ]; then
    summary || true
    exit 1
  fi
}

# Hosts da borda: os aliases de rede do compose.yaml, fonte única. O certificado lista cada um, sem curinga:
# o cluster responde no mesmo IP, e com o curinga o navegador reaproveitava a conexão HTTP/2 de um lado
# para falar com o outro (404 no login do SigNoz; spec 006).
edge_hosts() {
  sed -nE 's/^[[:space:]]*- ([a-z0-9-]+\.localtest\.me)[[:space:]]*$/\1/p' "$REPO_ROOT/compose.yaml" | sort -u
}

# Devolve 0 se o certificado da borda precisa ser (re)emitido (research R8).
edge_cert_needs_issue() {
  [ -f "$EDGE_CERT" ] && [ -f "$EDGE_KEY" ] || return 0
  openssl verify -CAfile "$CA_CERT" "$EDGE_CERT" >/dev/null 2>&1 || return 0
  openssl x509 -in "$EDGE_CERT" -noout -checkend "$RENEW_BEFORE" >/dev/null 2>&1 || return 0
  local names
  names="$(openssl x509 -in "$EDGE_CERT" -noout -ext subjectAltName | grep -oE 'DNS:[^, ]+' | cut -d: -f2 | sort -u)"
  [ "$names" = "$(edge_hosts)" ] || return 0
  return 1
}

EDGE_CERT_ISSUED=0
edge_cert() {
  section "certificado da borda"
  local hosts
  mapfile -t hosts < <(edge_hosts)
  [ "${#hosts[@]}" -gt 0 ] || die "nenhum host da borda em compose.yaml"
  if edge_cert_needs_issue; then
    command -v mkcert >/dev/null 2>&1 || die "mkcert não encontrado (rode task tools)"
    [ -d "$EDGE_CERT_DIR" ] || (umask 077 && mkdir "$EDGE_CERT_DIR")
    chmod 700 "$EDGE_CERT_DIR"
    mkcert -cert-file "$EDGE_CERT" -key-file "$EDGE_KEY" "${hosts[@]}" >/dev/null 2>&1 \
      || die "mkcert não emitiu o certificado da borda"
    chmod 600 "$EDGE_KEY"
    chmod 644 "$EDGE_CERT"
    EDGE_CERT_ISSUED=1
    ok "${#hosts[@]} hosts" "emitido, válido até $(openssl x509 -in "$EDGE_CERT" -noout -enddate | cut -d= -f2)"
  else
    ok "${#hosts[@]} hosts" "válido até $(openssl x509 -in "$EDGE_CERT" -noout -enddate | cut -d= -f2)"
  fi
}

# Abre o OpenBao quando inicializado e fechado (FR-007; research R7).
vault_unseal() {
  section "OpenBao"
  local st
  if ! st="$(bao_seal_status)"; then
    fail "OpenBao" "não responde em $BAO_URL"
    return
  fi
  if [ "$(jq -r .initialized <<<"$st")" != true ]; then
    ok "OpenBao" "não inicializado — rode task vault:init (uma vez)"
  elif [ "$(jq -r .sealed <<<"$st")" != true ]; then
    ok "OpenBao" "aberto"
  elif [ ! -s "$BAO_UNSEAL_KEY_FILE" ]; then
    fail "OpenBao" "fechado e sem chave em $BAO_UNSEAL_KEY_FILE; sem ela, só task down:purge recupera"
  elif bao_unseal; then
    ok "OpenBao" "aberto com a chave local"
  else
    fail "OpenBao" "a chave local não abriu o cofre"
  fi
}

cmd_up() {
  preflight
  edge_cert
  local was_running=0
  if traefik_running; then was_running=1; fi
  section "compose"
  compose_env
  PAYIN_EDGE_CONFIG="$(edge_config_id)"
  export PAYIN_EDGE_CONFIG
  if ! docker compose up -d --wait --wait-timeout "$WAIT_TIMEOUT"; then
    fail "serviços" "não ficaram saudáveis em ${WAIT_TIMEOUT}s; contêineres mantidos para diagnóstico"
    docker compose ps -a --format 'table {{.Service}}\t{{.Status}}'
    printf '\nlogs: docker compose logs <serviço> · limpar: task down\n'
    summary || true
    exit 1
  fi
  # O Traefik não relê o certificado padrão sozinho: reinicia se ele mudou com a borda no ar.
  if [ "$EDGE_CERT_ISSUED" -eq 1 ] && [ "$was_running" -eq 1 ]; then
    docker compose restart traefik >/dev/null
    compose_env
    docker compose up -d --wait --wait-timeout "$WAIT_TIMEOUT" traefik >/dev/null
  fi
  ok "serviços" "$(docker compose ps --format '{{.Service}}' | sort | paste -sd ' ')"
  vault_unseal
  summary
}

cmd_down() {
  section "compose"
  docker compose down --remove-orphans
  ok "plano corporativo" "parado; volumes preservados"
  summary
}

# Apaga os volumes do plano com confirmação; move estado e segredos produzidos (FR-017; research R15).
cmd_purge() {
  section "down:purge"
  local vols answer="${CONFIRM:-}" dest n
  vols="$(docker volume ls -q --filter label=com.docker.compose.project=payin-corp | paste -sd ' ')"
  printf 'Apaga contêineres e volumes do projeto payin-corp: %s\n' "${vols:-(nenhum volume)}"
  printf 'Apaga também o cluster kind %s (spec 004, FR-013)\n' "$CLUSTER_NAME"
  printf 'Move para %s/<data-hora>/: %s e %s\n' "$PURGED_DIR" "$TOFU_DIR" "$PRODUCED_SECRETS"
  # Projetos do GitLab sem espelho no GitHub não voltam sozinhos (spec 007).
  local project repo
  while read -r project repo; do
    github_repo_exists "$repo" </dev/null || printf '⚠ payin/%s não tem espelho confirmado no GitHub: o conteúdo se PERDE\n' "$project"
  done < <(github_mirror_pairs)
  if [ -z "$answer" ]; then
    if [ -t 0 ]; then
      read -r -p 'Digite payin-corp para confirmar: ' answer || true
    else
      read -r answer || true
    fi
  fi
  [ "$answer" = "payin-corp" ] || die "confirmação não recebida; nada foi apagado"

  # O cluster depende do cofre e do GitLab que vão embora (o estado de tofu/cluster sai com o resto).
  "$REPO_ROOT/scripts/cluster.sh" delete | grep -E '^(✔|✘)'

  docker compose --profile test down -v --remove-orphans
  ok "volumes" "apagados"

  dest="$PURGED_DIR/$(date +%Y%m%d-%H%M%S)"
  (umask 077 && mkdir -p "$dest")
  chmod 700 "$PURGED_DIR"
  if [ -d "$TOFU_DIR" ]; then mv "$TOFU_DIR" "$dest/tofu"; ok "estado do OpenTofu" "movido para $dest"; fi
  for n in $PRODUCED_SECRETS; do
    if [ -e "$SECRETS_DIR/$n" ]; then mv "$SECRETS_DIR/$n" "$dest/"; ok "$n" "movido para $dest"; fi
  done
  summary
}

case "${1:-}" in
  up) cmd_up ;;
  down) cmd_down ;;
  purge) cmd_purge ;;
  *) die "uso: $0 up|down|purge" ;;
esac
