#!/usr/bin/env bash
# task golden:hello ENV=dev|hml: chama o hello-kotlin com token real e segue o trace até o SigNoz
# (spec 008, FR-007). O coletor guarda ~20% dos traces normais: são 40 chamadas, e basta uma completa.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/telemetry.sh
source "$REPO_ROOT/scripts/lib/telemetry.sh"
cd "$REPO_ROOT"

ENV_NAME="${1:-dev}"
case "$ENV_NAME" in dev|hml) ;; *) die "ambiente inválido: $ENV_NAME (use dev ou hml)" ;; esac
CALLS=40
BASE="https://hello-kotlin.$ENV_NAME.localtest.me"
TOKEN_URL="https://sso.localtest.me/realms/payin/protocol/openid-connect/token"

token() { # [escopo]
  curl -sS --fail --max-time 10 "$TOKEN_URL" -d grant_type=client_credentials -d client_id=golden-demo ${1:+-d "scope=$1"} \
    --data-urlencode client_secret@<(tr -d '\n' < "$SECRETS_DIR/oidc-golden-demo-client-secret") | jq -r .access_token
}
status() { # <token ou vazio> [opções do curl]
  local t="$1"; shift
  curl -sS -o /dev/null -w '%{http_code}' --max-time 10 ${t:+-H @<(printf 'Authorization: Bearer %s' "$t")} "$@" --get "$BASE/v1/hello"
}
expect() { if [ "$2" = "$3" ]; then ok "$1" "$2"; else fail "$1" "$2, esperado $3"; fi; }

section "hello-kotlin em $ENV_NAME"
k -n "payin-$ENV_NAME" get deployment hello-kotlin >/dev/null 2>&1 || die "hello-kotlin não está em $ENV_NAME"
ok "versão" "$(curl -sS --max-time 10 "$BASE/status" | jq -r .version) $(k -n "payin-$ENV_NAME" get deployment hello-kotlin \
  -o jsonpath='{.spec.template.spec.containers[0].image}' | sed 's/.*@//' | cut -c1-19)"

section "autenticação"
expect "sem token" "$(status "")" 401
expect "sem o escopo" "$(status "$(token)")" 403
scoped="$(token hello:read)"
expect "com hello:read" "$(status "$scoped")" 200
expect "nome inválido" "$(status "$scoped" --data-urlencode "name= ")" 400

section "telemetria"
# Ids aleatórios: o amostrador decide por um hash do id, e ids em sequência teriam todos o mesmo destino.
traces=(); codes=""; marker="prova$(openssl rand -hex 6)"
for ((i = 0; i < CALLS; i++)); do
  traces+=("$(openssl rand -hex 16)")
  codes+="$(status "$scoped" -d "name=$marker" -H "traceparent: 00-${traces[i]}-$(openssl rand -hex 8)-01") "
done
if [ "$(tr ' ' '\n' <<<"$codes" | grep -c '^200$')" = "$CALLS" ]; then ok "chamadas" "$CALLS com 200"; else fail "chamadas" "nem todas com 200: $codes"; fi
ids="[$(printf "'%s'," "${traces[@]}" | sed 's/,$//')]"

found=0; logs=0; limit=$((SECONDS + 50))
while [ $SECONDS -lt $limit ]; do
  read -r found logs < <(ch --param_ids="$ids" <<'SQL' | tr '\t' ' '
SELECT
  (SELECT uniqExact(trace_id) FROM signoz_traces.distributed_signoz_index_v3
   WHERE has({ids:Array(String)}, trace_id) AND resources_string['service.name'] = 'hello-kotlin' AND timestamp > now() - INTERVAL 10 MINUTE),
  (SELECT uniqExact(trace_id) FROM signoz_logs.distributed_logs_v2
   WHERE has({ids:Array(String)}, trace_id) AND timestamp > toUnixTimestamp64Nano(now64(9) - INTERVAL 10 MINUTE))
SQL
)
  [ "${found:-0}" -ge 1 ] && [ "${logs:-0}" -ge "$CALLS" ] && break
  sleep 3
done
if [ "${found:-0}" -ge 1 ]; then ok "trace" "$found de $CALLS guardados pela amostragem"; else fail "trace" "nenhum trace do serviço no SigNoz"; fi
if [ "${logs:-0}" -ge "$CALLS" ]; then ok "log" "$logs de $CALLS chamadas com o trace_id"; else fail "log" "${logs:-0} de $CALLS chamadas com o trace_id"; fi

# O nome é dado pessoal: não pode estar em log nem trace, do serviço ou da borda (constituição do serviço, P4).
leaks="$(ch --param_m="%$marker%" <<'SQL'
SELECT (SELECT count() FROM signoz_logs.distributed_logs_v2
        WHERE timestamp > toUnixTimestamp64Nano(now64(9) - INTERVAL 10 MINUTE)
          AND (body LIKE {m:String} OR toString(attributes_string) LIKE {m:String}))
     + (SELECT count() FROM signoz_traces.distributed_signoz_index_v3
        WHERE timestamp > now() - INTERVAL 10 MINUTE AND toString(attributes_string) LIKE {m:String})
SQL
)"
if [ "$leaks" = 0 ]; then ok "dado pessoal" "o nome não aparece em log nem em trace"; else fail "dado pessoal" "o nome aparece em ${leaks:-?} registros"; fi
summary
