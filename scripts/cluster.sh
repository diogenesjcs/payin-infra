#!/usr/bin/env bash
# task cluster:up | cluster:stop | cluster:recreate: cluster kind local ligado ao plano corporativo.
# cluster.sh delete apaga o cluster sem perguntar (usado pelo corp.sh purge, que já confirmou).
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
GITOPS_URL="https://gitlab.localtest.me/$GITOPS_PROJECT.git"
ARGOCD_CHART_REPO="https://argoproj.github.io/argo-helm"
ARGOCD_CHART_VERSION="10.20.12"
# Caminhos do cofre que o cluster consome (data-model, Caminhos novos).
KV_PATHS="platform/ca platform/argocd/repo platform/argocd/oidc-client-secret platform/gitlab-runner/token platform/gitlab-runner/integration-token platform/registry"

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
  for svc in traefik openbao gitlab mailpit; do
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

# Traefik, OpenBao e Mailpit na rede kind; CoreDNS manda os hosts corporativos para o Traefik
# (research R3). O Mailpit recebe os alertas do SigNoz por SMTP em payin-mail:1025 (spec 006, R7).
connect_planes() {
  section "rede entre os planos"
  local svc c net_alias
  for svc in traefik openbao mailpit; do
    c="$(corp_container "$svc")"
    # Traefik ligado antes das specs 007 e 008, sem os nomes do registry e do GitLab: religa com todos.
    if [ "$svc" = traefik ] && docker inspect -f '{{json .NetworkSettings.Networks.kind}}' "$c" \
        | jq -e '. != null and ((.Aliases // []) | contains(["registry.localtest.me", "gitlab.localtest.me"]) | not)' >/dev/null; then
      docker network disconnect kind "$c"
    fi
    if docker inspect -f '{{json .NetworkSettings.Networks}}' "$c" | jq -e 'has("kind")' >/dev/null; then
      ok "$svc" "já na rede kind"
    else
      net_alias=()
      case "$svc" in
        # O containerd dos nós usa o DNS do Docker, não o CoreDNS (spec 007, research R3). O registry manda
        # buscar o token no GitLab: o nó precisa dos dois nomes.
        traefik) net_alias=(--alias payin-edge --alias registry.localtest.me --alias gitlab.localtest.me) ;;
        mailpit) net_alias=(--alias payin-mail) ;;
      esac
      docker network connect "${net_alias[@]}" kind "$c"
      ok "$svc" "ligado à rede kind${net_alias:+ como ${net_alias[1]}}"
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

apply_stdin() { k apply -f - >/dev/null; }

# Argo CD mínimo, credencial do gitops e a aplicação root; o resto é do GitOps (research R4, R5).
argocd_bootstrap() {
  section "Argo CD"
  local ns
  for ns in argocd external-secrets observability; do
    k create namespace "$ns" --dry-run=client -o yaml | apply_stdin
    k -n "$ns" create configmap payin-ca --from-file=ca.crt="$CA_CERT" --dry-run=client -o yaml | apply_stdin
  done
  k -n argocd create configmap argocd-tls-certs-cm --from-file=gitlab.localtest.me="$CA_CERT" \
    --from-file=registry.localtest.me="$CA_CERT" --dry-run=client -o yaml \
    | k label --local -f - app.kubernetes.io/name=argocd-tls-certs-cm app.kubernetes.io/part-of=argocd -o yaml \
    | apply_stdin
  ok "CA local" "ConfigMaps payin-ca e argocd-tls-certs-cm"

  # Depois da primeira sincronização, o ExternalSecret repo-gitops assume este Secret.
  if k -n argocd get secret repo-gitops >/dev/null 2>&1; then
    ok "repositório gitops" "credencial presente"
  else
    bao_kv platform/argocd/repo | jq --arg url "$GITOPS_URL" '{
      apiVersion: "v1", kind: "Secret",
      metadata: {name: "repo-gitops", namespace: "argocd",
                 labels: {"argocd.argoproj.io/secret-type": "repository"}},
      stringData: {type: "git", url: $url,
                   username: .data.data.username, password: .data.data.password}}' | apply_stdin
    ok "repositório gitops" "credencial criada a partir do OpenBao"
  fi

  # Instalado uma vez; depois a aplicação argocd do gitops gere o próprio Argo CD.
  if helm --kube-context "$KUBE_CONTEXT" -n argocd status argocd >/dev/null 2>&1; then
    ok "argocd" "instalado"
  else
    if ! helm --kube-context "$KUBE_CONTEXT" install argocd argo-cd --repo "$ARGOCD_CHART_REPO" \
        --version "$ARGOCD_CHART_VERSION" -n argocd -f cluster/argocd-bootstrap.yaml \
        --wait --timeout 10m >/dev/null; then
      fail "argocd" "helm install falhou"; summary || true; exit 1
    fi
    ok "argocd" "chart $ARGOCD_CHART_VERSION instalado"
  fi

  gitlab_file bootstrap/root.yaml | apply_stdin
  ok "root" "aplicada a partir do gitops"
}

# Espera todas as aplicações Synced/Healthy (CLUSTER_WAIT_TIMEOUT).
wait_apps() {
  section "aplicações"
  local deadline=$((SECONDS + CLUSTER_WAIT_TIMEOUT)) out
  while :; do
    out="$(k -n argocd get applications.argoproj.io -o json 2>/dev/null | jq -r \
      '.items[] | "\(.metadata.name) \(.status.sync.status // "-") \(.status.health.status // "-")"' | sort)"
    if grep -q '^root ' <<<"$out" && [ "$(wc -l <<<"$out")" -gt 1 ] && ! grep -vq ' Synced Healthy$' <<<"$out"; then
      ok "aplicações" "$(wc -l <<<"$out") Synced/Healthy: $(cut -d' ' -f1 <<<"$out" | paste -sd ' ')"
      return 0
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
      fail "aplicações" "fora de Synced/Healthy depois de ${CLUSTER_WAIT_TIMEOUT}s:"
      grep -v ' Synced Healthy$' <<<"$out" | sed 's/^/    /'
      summary || true
      exit 1
    fi
    sleep 10
  done
}

# Aplicações sincronizadas não bastam: o Envoy do Gateway não é recurso do Argo CD e demora a
# voltar depois de religar os nós. Confere o caminho inteiro (Traefik → Gateway → Argo CD).
wait_edge() {
  local i code
  for i in $(seq 1 60); do
    code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 https://argocd.localtest.me 2>/dev/null || true)"
    if [ "$code" = 200 ]; then ok "borda" "https://argocd.localtest.me responde 200"; return 0; fi
    sleep 2
  done
  fail "borda" "https://argocd.localtest.me não respondeu 200 em 120s (último: $code)"
  summary || true
  exit 1
}

cmd_up() {
  preflight
  cluster_start
  connect_planes
  section "OpenBao"
  vault_auth
  argocd_bootstrap
  wait_apps
  wait_edge
  summary
  printf '\nArgo CD: https://argocd.localtest.me (login pelo Keycloak)\n'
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

cluster_delete() {
  if cluster_exists; then
    kind delete cluster --name "$CLUSTER_NAME" >/dev/null 2>&1
    ok "kind" "cluster $CLUSTER_NAME apagado"
  else
    ok "kind" "sem cluster $CLUSTER_NAME"
  fi
}

# Apaga e sobe de novo a partir do gitops; o plano corporativo não é tocado (FR-013).
cmd_recreate() {
  local answer="${CONFIRM:-}"
  printf 'Apaga o cluster %s (nós e tudo o que roda nele) e sobe de novo a partir do gitops.\n' "$CLUSTER_NAME"
  if [ -z "$answer" ]; then
    if [ -t 0 ]; then read -r -p 'Digite payin-cluster para confirmar: ' answer || true
    else read -r answer || true; fi
  fi
  [ "$answer" = "payin-cluster" ] || die "confirmação não recebida; nada foi apagado"
  # Pré-voo antes de apagar: sem plano corporativo pronto, o cluster fica como está.
  preflight
  section "recriação"
  cluster_delete
  cmd_up
}

cmd_delete() {
  section "cluster"
  cluster_delete
}

case "${1:-}" in
  up) cmd_up ;;
  stop) cmd_stop ;;
  recreate) cmd_recreate ;;
  delete) cmd_delete ;;
  *) die "uso: $0 up|stop|recreate|delete" ;;
esac
