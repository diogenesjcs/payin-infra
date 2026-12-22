#!/usr/bin/env bash
# task cluster:up | cluster:stop: cluster kind local ligado ao plano corporativo.
# Contrato: specs/004-cluster-gitops/contracts/cli.md (research R2 a R6).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/ports.sh
source "$REPO_ROOT/scripts/lib/ports.sh"
# shellcheck source=lib/openbao.sh
source "$REPO_ROOT/scripts/lib/openbao.sh"
cd "$REPO_ROOT"

GITLAB_API="https://gitlab.localtest.me/api/v4"
GITOPS_PROJECT="payin/platform/gitops"
# Caminhos do cofre que o cluster consome (data-model, Caminhos novos).
KV_PATHS="platform/ca platform/argocd/repo platform/argocd/oidc-client-secret platform/gitlab-runner/token"

k() { kubectl --context "$KUBE_CONTEXT" "$@"; }

cluster_exists() { kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; }
cluster_running() {
  [ "$(docker inspect -f '{{.State.Running}}' "$CLUSTER_NAME-control-plane" 2>/dev/null)" = true ]
}

# Leituras autenticadas: token só por arquivo, nunca por argumento.
bao_kv() {
  curl -sS --fail --max-time 10 -H @<(printf 'X-Vault-Token: %s' "$(cat "$BAO_ROOT_TOKEN_FILE")") \
    "$BAO_URL/v1/kv/data/$1"
}
gitlab_file() {
  local p; p="$(jq -rn --arg s "$1" '$s|@uri')"
  curl -sS --fail --max-time 10 -H @<(printf 'PRIVATE-TOKEN: %s' "$(cat "$SECRETS_DIR/gitlab-admin-token")") \
    "$GITLAB_API/projects/${GITOPS_PROJECT//\//%2F}/repository/files/$p/raw?ref=main"
}

# Contêiner de um serviço do plano corporativo (vazio se não está rodando).
corp_container() { docker compose ps -q --status running "$1" 2>/dev/null; }

preflight() {
  section "pré-voo"
  if timeout 10 docker info >/dev/null 2>&1; then ok "docker" "responde"
  else fail "docker" "não responde (Docker Desktop ligado e integrado a esta distro?)"; summary || true; exit 1; fi

  if [ -f "$CA_CERT" ]; then ok "CA local" "presente"; else fail "CA local" "ausente — rode task ca:init"; fi

  local svc st p busy
  for svc in traefik openbao gitlab; do
    if [ -n "$(corp_container "$svc")" ]; then ok "$svc" "no ar"; else fail "$svc" "parado — rode task up:corp"; fi
  done

  if ! st="$(bao_seal_status 2>/dev/null)"; then fail "OpenBao" "não responde"
  elif [ "$(jq -r .sealed <<<"$st")" != false ]; then fail "OpenBao" "fechado ou não inicializado — rode task up:corp"
  else
    ok "OpenBao" "aberto"
    for p in $KV_PATHS; do
      if bao_kv "$p" >/dev/null 2>&1; then ok "kv/$p" "presente"; else fail "kv/$p" "ausente — rode task tofu:apply"; fi
    done
  fi

  if gitlab_file bootstrap/root.yaml >/dev/null 2>&1; then ok "gitops" "bootstrap/root.yaml presente"
  else fail "gitops" "sem bootstrap/root.yaml na main de $GITOPS_PROJECT"; fi

  if cluster_running; then
    ok "portas $CLUSTER_EDGE_PORT $CLUSTER_API_PORT" "já com o cluster $CLUSTER_NAME"
  else
    ports_scan
    for p in $CLUSTER_EDGE_PORT $CLUSTER_API_PORT; do
      busy="$(port_busy "$p")"
      if [ -z "$busy" ]; then ok "porta $p" "livre"; else fail "porta $p" "ocupada ($busy)"; fi
    done
  fi

  if [ "$OUT_FAILED" -gt 0 ]; then summary || true; exit 1; fi
}

wait_api() {
  local i
  for i in $(seq 1 60); do
    k get --raw /readyz >/dev/null 2>&1 && return 0
    sleep 2
  done
  return 1
}

# Cria o cluster, ou religa os nós parados (FR-001, FR-013).
cluster_start() {
  section "cluster"
  if ! cluster_exists; then
    local cfg; cfg="$(mktemp)"
    sed "s|@CA_CERT@|$CA_CERT|" cluster/kind.yaml > "$cfg"
    if ! kind create cluster --config "$cfg" --wait 180s >"$cfg.log" 2>&1; then
      fail "kind" "criação falhou:"; tail -20 "$cfg.log"; rm -f "$cfg" "$cfg.log"; summary || true; exit 1
    fi
    rm -f "$cfg" "$cfg.log"
    # Os nós confiam na CA local (pull do registry corporativo, F3).
    local n
    for n in $CLUSTER_NODES; do
      docker exec "$n" sh -c 'update-ca-certificates >/dev/null 2>&1 && systemctl restart containerd'
    done
    ok "kind" "cluster $CLUSTER_NAME criado; nós confiam na CA local"
  elif ! cluster_running; then
    # shellcheck disable=SC2086
    docker start $CLUSTER_NODES >/dev/null
    ok "kind" "nós religados"
  else
    ok "kind" "cluster $CLUSTER_NAME no ar"
  fi
  wait_api || { fail "API" "não respondeu em 120s"; summary || true; exit 1; }
  k wait --for=condition=Ready nodes --all --timeout=180s >/dev/null \
    || { fail "nós" "não ficaram Ready"; summary || true; exit 1; }
  ok "nós" "$(k get nodes --no-headers | wc -l) Ready"
}

# Traefik e OpenBao na rede kind; CoreDNS manda os hosts corporativos para o Traefik (research R3).
connect_planes() {
  section "rede entre os planos"
  local svc c net_alias
  for svc in traefik openbao; do
    c="$(corp_container "$svc")"
    if docker inspect -f '{{json .NetworkSettings.Networks}}' "$c" | jq -e 'has("kind")' >/dev/null; then
      ok "$svc" "já na rede kind"
    else
      net_alias=(); [ "$svc" = traefik ] && net_alias=(--alias payin-edge)
      docker network connect "${net_alias[@]}" kind "$c"
      ok "$svc" "ligado à rede kind${net_alias:+ como payin-edge}"
    fi
  done
  # O ConfigMap nasce do kubeadm, sem anotação do apply: compara e aplica do lado do servidor.
  if ! k diff -f cluster/coredns.yaml >/dev/null 2>&1; then
    k apply --server-side --force-conflicts -f cluster/coredns.yaml >/dev/null
    k -n kube-system rollout restart deploy/coredns >/dev/null
    k -n kube-system rollout status deploy/coredns --timeout=120s >/dev/null
    ok "CoreDNS" "reescrita dos hosts corporativos aplicada"
  else
    ok "CoreDNS" "reescrita dos hosts corporativos em vigor"
  fi
}

# Auth Kubernetes do OpenBao com a CA do cluster atual (research R6).
vault_auth() {
  "$REPO_ROOT/scripts/tofu.sh" apply cluster | grep -E '^(✔|✘) +cluster' \
    || { fail "tofu cluster" "falhou; detalhes em $TOFU_DIR/cluster/last-apply.log"; summary || true; exit 1; }
}

cmd_up() {
  preflight
  cluster_start
  connect_planes
  section "OpenBao"
  vault_auth
  summary
}

cmd_stop() {
  section "cluster"
  if ! cluster_exists; then ok "kind" "sem cluster $CLUSTER_NAME"
  elif ! cluster_running; then ok "kind" "já parado"
  else
    # shellcheck disable=SC2086
    docker stop $CLUSTER_NODES >/dev/null
    ok "kind" "nós parados; cluster preservado"
  fi
  summary
}

case "${1:-}" in
  up) cmd_up ;;
  stop) cmd_stop ;;
  *) die "uso: $0 up|stop" ;;
esac
