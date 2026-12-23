#!/usr/bin/env bash
# task telemetry:probe ENV=dev|hml: prova de logs, traces, amostragem e redação (spec 006, US1 e US2;
# contrato em contracts/cli.md). Código 0 só se todos os passos passarem.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/telemetry.sh
source "$REPO_ROOT/scripts/lib/telemetry.sh"
cd "$REPO_ROOT"

ENV_NAME="${1:-}"
case "$ENV_NAME" in
  dev|hml) ;;
  *) echo "uso: task telemetry:probe ENV=dev|hml" >&2; exit 2 ;;
esac
NS="payin-$ENV_NAME"
JOB=telemetry-probe
FORWARD_PID=""
trap '[ -z "$FORWARD_PID" ] || kill "$FORWARD_PID" 2>/dev/null || true' EXIT
abort() { summary || true; exit 1; }

section "prova de telemetria em $NS"
probe_image || abort
signoz_forward || abort

run="$(openssl rand -hex 6)"
trace="$(openssl rand -hex 16)"
start=$SECONDS
probe_job "$JOB" "$NS" '["emit"]' "$run" "$trace"
if ! k -n "$NS" wait --for=condition=complete "job/$JOB" --timeout=60s >/dev/null 2>&1; then
  k -n "$NS" logs "job/$JOB" --tail=1 2>&1 | grep '^erro:' || true
  fail "emissão" "o Job não terminou"; abort
fi
pod="$(k -n "$NS" get pod -l "job-name=$JOB" -o jsonpath='{.items[0].metadata.name}')"
emitted=$SECONDS

# search <logs|traces> <filtro>: pela API, como a interface faz.
search() {
  local now; now="$(date +%s)"
  jq -n --arg s "$1" --arg f "$2" --argjson a "$(((now - 900) * 1000))" --argjson b "$(((now + 60) * 1000))" \
    '{schemaVersion: "v1", start: $a, end: $b, requestType: "raw", compositeQuery: {queries: [{type: "builder_query",
      spec: {name: "A", signal: $s, filter: {expression: $f}, limit: 10}}]}}' |
    curl -sS --max-time 15 -H 'Content-Type: application/json' -d @- "$SIGNOZ_URL/api/v5/query_range" |
    jq -c '[.data.data.results[]?.rows[]?.data]'
}
# until_found <segundos> <comando...>: repete até a saída ser "true".
until_true() {
  local limit=$((SECONDS + $1)); shift
  while :; do
    [ "$("$@" 2>/dev/null)" = true ] && return 0
    [ $SECONDS -ge $limit ] && return 1
    sleep 2
  done
}

# US1-1
log_ok() {
  search logs "trace_id = '$trace'" | jq --arg ns "$NS" --arg pod "$pod" --arg env "$ENV_NAME" \
    'any(.[]; .resources_string as $r | (.body | contains("prova-correlacao")) and $r["k8s.namespace.name"] == $ns
      and $r["k8s.pod.name"] == $pod and $r["k8s.container.name"] == "probe" and $r["deployment.environment.name"] == $env)'
}
if until_true 60 log_ok; then ok "log" "pesquisável com atributos k8s ($((SECONDS - emitted)) s)"
else fail "log" "não apareceu em 60 s com namespace, pod, contêiner e ambiente"; fi

# US1-2
trace_ok() {
  ch --param_t="$trace" --param_ns="$NS" --param_pod="$pod" --param_env="$ENV_NAME" <<'SQL' | grep -qx 1 && echo true
SELECT count() FROM signoz_traces.distributed_signoz_index_v3
WHERE trace_id = {t:String} AND has_error AND resources_string['k8s.namespace.name'] = {ns:String}
  AND resources_string['k8s.pod.name'] = {pod:String} AND resources_string['deployment.environment.name'] = {env:String}
SQL
}
if until_true 60 trace_ok && [ "$(search traces "trace_id = '$trace'" | jq 'length > 0')" = true ]; then
  ok "trace com erro" "pesquisável e ligado ao log pelo trace_id"
else fail "trace com erro" "não encontrado com os atributos k8s"; fi

# US1-3: a métrica sai antes da amostragem (a cada 15 s); a decisão leva 10 s.
calls() {
  ch --param_pod="$pod" <<'SQL'
SELECT toUInt64(sum(value)) FROM signoz_metrics.distributed_samples_v4
WHERE metric_name = 'payin.spans.calls' AND fingerprint IN (
  SELECT fingerprint FROM signoz_metrics.distributed_time_series_v4
  WHERE metric_name = 'payin.spans.calls' AND JSONExtractString(labels, 'k8s.pod.name') = {pod:String}
    AND JSONExtractString(labels, 'span.name') = 'prova saudavel')
SQL
}
calls_ok() { [ "$(calls)" = 200 ] && echo true; }
kept() {
  ch --param_pod="$pod" --param_n="$1" <<'SQL'
SELECT uniqExact(trace_id) FROM signoz_traces.distributed_signoz_index_v3
WHERE resources_string['k8s.pod.name'] = {pod:String} AND name = {n:String}
SQL
}
special_ok() { [ "$(kept 'prova com erro')/$(kept 'prova lenta')" = 5/5 ] && echo true; }
if until_true 60 calls_ok; then ok "métrica de chamadas" "200 de 200, contadas antes da amostragem"
else fail "métrica de chamadas" "$(calls) de 200"; fi
if until_true 30 special_ok; then ok "erros e lentos" "10 de 10 guardados"
else fail "erros e lentos" "$(kept 'prova com erro') de 5 com erro, $(kept 'prova lenta') de 5 lentos"; fi
# 20% de 200 = 40, desvio 5,7; a faixa cobre mais de 4 desvios.
n="$(kept 'prova saudavel')"
if [ "$n" -ge 15 ] && [ "$n" -le 65 ]; then ok "amostragem" "$n de 200 traces saudáveis guardados"
else fail "amostragem" "$n de 200 guardados (esperado: 15 a 65)"; fi

# US2: todas as linhas do pod, com todas as colunas, em JSON. Espera as três formas de cada caso.
cases="$PROBE_DIR/cases.json"
want="$(jq '(.sensitive + .harmless) | length' "$cases")"
dump="$(mktemp)"
trap '[ -z "$FORWARD_PID" ] || kill "$FORWARD_PID" 2>/dev/null || true; rm -f "$dump"' EXIT
stored() {
  ch --param_pod="$pod" >"$dump" <<'SQL'
SET output_format_json_quote_64bit_integers = 0;
SELECT 'log' AS tipo, * FROM signoz_logs.distributed_logs_v2
  WHERE resources_string['k8s.pod.name'] = {pod:String} AND body LIKE '%caso%' FORMAT JSONEachRow;
SELECT 'span' AS tipo, * FROM signoz_traces.distributed_signoz_index_v3
  WHERE resources_string['k8s.pod.name'] = {pod:String} AND mapContains(attributes_string, 'caso') FORMAT JSONEachRow;
SQL
  jq -s --argjson n "$want" '([.[] | select(.tipo == "log")] | length) == 2 * $n and ([.[] | select(.tipo == "span")] | length) == $n' "$dump"
}
if until_true 45 stored; then ok "casos guardados" "$want casos em texto, JSON e span"
else fail "casos guardados" "$(jq -rs 'group_by(.tipo) | map("\(.[0].tipo)=\(length)") | join(" ")' "$dump") (esperado: log=$((2 * want)) span=$want)"; fi

# Compara sem separadores e também com o número em ponto flutuante, forma em que um PAN poderia escapar.
leaks="$(jq -rs --slurpfile c "$cases" '
  . as $rows | $c[0].sensitive[] | . as $case
  | (.needle | gsub("[ .\\-/]"; "")) as $bare
  | [$rows[] | . as $r | [.. | scalars | tostring] | map(select(
      contains($case.needle) or (gsub("[ .\\-/]"; "") | contains($bare))
      or (($bare | test("^[0-9]+$")) and ((tonumber? // -1) == ($bare | tonumber))))) | select(length > 0) | $r.tipo]
  | select(length > 0) | "\($case.name) (\(unique | join(", ")))"' "$dump")"
if [ -z "$leaks" ]; then ok "redação" "0 valores sensíveis em $(jq '.sensitive | length' "$cases") casos"
else fail "redação" "vazou: $(paste -sd';' <<<"$leaks")"; fi

# Inofensivos: texto, JSON e span de cada caso trazem o valor.
lost="$(jq -rs --slurpfile c "$cases" '
  . as $rows | $c[0].harmless[] | . as $case
  | [$rows[] | select([.. | scalars | tostring] | any(contains($case.needle)))] | length
  | select(. != 3) | "\($case.name) (\(.) de 3)"' "$dump")"
if [ -z "$lost" ]; then ok "inofensivos" "$(jq '.harmless | length' "$cases") casos intactos"
else fail "inofensivos" "alterados: $(paste -sd';' <<<"$lost")"; fi

[ -z "${KEEP_DUMP:-}" ] || cp "$dump" "$KEEP_DUMP"
k -n "$NS" delete job "$JOB" --wait=false >/dev/null
echo "duração: $((SECONDS - start)) s"
summary
