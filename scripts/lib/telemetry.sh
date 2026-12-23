#!/usr/bin/env bash
# Partes comuns das provas de telemetria (spec 006). Exige output.sh e paths.sh carregados.
PROBE_DIR=tests/telemetry-probe
k() { kubectl --context "$KUBE_CONTEXT" "$@"; }

# Constrói e carrega a imagem do emissor; a tag vem do conteúdo. Deixa o nome em PROBE_IMAGE.
probe_image() {
  local tag
  tag="$(cat "$PROBE_DIR"/{go.mod,main.go,cases.json,Dockerfile} | sha256sum | cut -c1-12)"
  PROBE_IMAGE="payin-telemetry-probe:$tag"
  docker image inspect "$PROBE_IMAGE" >/dev/null 2>&1 || docker build -q -t "$PROBE_IMAGE" "$PROBE_DIR" >/dev/null \
    || { fail "imagem" "docker build falhou"; return 1; }
  kind load docker-image "$PROBE_IMAGE" --name "$CLUSTER_NAME" >/dev/null 2>&1 \
    || { fail "imagem" "kind load falhou (cluster no ar?)"; return 1; }
  ok "imagem" "$PROBE_IMAGE"
}

# probe_job <nome> <namespace> <args em JSON> [run] [trace] [duração]
probe_job() {
  k -n "$2" delete job "$1" --ignore-not-found --wait=true >/dev/null
  sed -e "s|@NAME@|$1|" -e "s|@NS@|$2|" -e "s|@IMAGE@|$PROBE_IMAGE|" -e "s|@ARGS@|$3|" \
      -e "s|@RUN@|${4:-}|" -e "s|@TRACE@|${5:-}|" -e "s|@DURATION@|${6:-}|" "$PROBE_DIR/job.yaml" | k apply -f - >/dev/null
}

# Porta local livre para o SigNoz, só enquanto o script roda. Deixa o endereço em SIGNOZ_URL.
signoz_forward() {
  local log i port
  log="$(mktemp)"
  # kubectl direto, sem a função k: o kill no fim precisa atingir o processo, não um subshell. O túnel
  # dá acesso de administrador ao SigNoz e não pode sobrar.
  kubectl --context "$KUBE_CONTEXT" -n observability port-forward svc/signoz :8080 >"$log" 2>&1 &
  FORWARD_PID=$!
  for ((i = 0; i < 20; i++)); do
    port="$(sed -nE 's/^Forwarding from 127\.0\.0\.1:([0-9]+).*/\1/p' "$log")"
    [ -n "$port" ] && break
    sleep 0.5
  done
  rm -f "$log"
  [ -n "$port" ] || { fail "SigNoz" "port-forward falhou"; return 1; }
  SIGNOZ_URL="http://127.0.0.1:$port"
}

# Consulta direta no armazenamento: vê todas as colunas, não só o que a interface mostra. SQL na entrada.
ch() {
  k -n observability exec -i chi-signoz-clickhouse-cluster-0-0-0 -c clickhouse -- clickhouse-client --multiquery "$@"
}
