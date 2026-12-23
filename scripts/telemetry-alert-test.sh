#!/usr/bin/env bash
# task telemetry:alert-test: provoca a condição da regra "payin: prova de alerta" e espera o e-mail no
# Mailpit em até 5 minutos (spec 006, US4; contrato em contracts/cli.md).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/telemetry.sh
source "$REPO_ROOT/scripts/lib/telemetry.sh"
cd "$REPO_ROOT"

NS=payin-dev
JOB=telemetry-alert-test
RULE="payin: prova de alerta"
MAIL=https://mail.localtest.me/api/v1
FORWARD_PID=""
trap '[ -z "$FORWARD_PID" ] || kill "$FORWARD_PID" 2>/dev/null || true' EXIT
abort() { summary || true; exit 1; }

section "prova de alerta"
probe_image || abort
signoz_forward || abort

# Uma única regra com o nome, e o último estado do histórico. A lista de regras não serve: depois de um
# reinício do SigNoz ela responde "inactive" até a primeira avaliação, com o alerta ainda aberto.
rule_id="$(curl -sS --max-time 10 "$SIGNOZ_URL/api/v3/rules?limit=100" | jq -r --arg r "$RULE" '[.data.rules[] | select(.alert == $r) | .id] | if length == 1 then .[0] else empty end')"
[ -n "$rule_id" ] || { fail "regra" "$RULE: ausente ou duplicada"; abort; }
state() {
  local now; now="$(date +%s)"
  curl -sS --max-time 10 "$SIGNOZ_URL/api/v2/rules/$rule_id/history/timeline?start=$(((now - 86400) * 1000))&end=$(((now + 60) * 1000))&limit=50" |
    jq -r '[.data.items[]?] | max_by(.unixMilli) | .state // "inactive"'
}
# Zera por 2 min: um ponto só cai no mesmo minuto do último valor 1, e a regra continuaria ativa.
zero() {
  probe_job "$JOB" "$NS" '["metric", "0"]' "" "" "$1"
  k -n "$NS" wait --for=jsonpath='{.status.ready}'=1 "job/$JOB" --timeout=60s >/dev/null 2>&1
}

# Com a regra ativa não há e-mail novo: encerra antes.
if [ "$(state)" = firing ]; then
  echo "regra ainda ativa de uma execução anterior: zerando a métrica (até 5 min)"
  zero 5m || true
  limit=$((SECONDS + 300))
  while [ "$(state)" = firing ] && [ $SECONDS -lt $limit ]; do sleep 5; done
  # O encerramento precisa passar por uma janela de agrupamento (1 min) antes do novo disparo.
  sleep 65
fi
st="$(state)"
if [ "$st" = inactive ]; then ok "regra" "$RULE (inativa)"; else fail "regra" "$RULE: $st"; abort; fi

since="$(date +%s)"
start=$SECONDS
probe_job "$JOB" "$NS" '["metric", "1"]' "" "" 5m
mail_id() {
  curl -sS --max-time 10 --get "$MAIL/search" --data-urlencode 'query=to:oncall@payin.test subject:"prova de alerta"' -d limit=20 |
    jq -r --argjson t "$since" '[.messages[] | select((.Created | sub("\\.[0-9]+"; "") | fromdateiso8601) >= $t)
      | select(.Subject | test("firing"; "i"))] | .[0].ID // empty'
}
id=""
while [ $((SECONDS - start)) -lt 300 ]; do
  id="$(mail_id)" && [ -n "$id" ] && break
  sleep 3
done
if [ -n "$id" ]; then ok "e-mail" "chegou ao Mailpit em $((SECONDS - start)) s"
else fail "e-mail" "não chegou em 5 min (estado da regra: $(state))"; fi
if [ -n "$id" ]; then
  if curl -sS --max-time 10 "$MAIL/message/$id" | jq -e '(.HTML + .Text) | contains("https://signoz.localtest.me")' >/dev/null; then
    ok "link" "aponta para https://signoz.localtest.me"
  else fail "link" "o e-mail não aponta para https://signoz.localtest.me"; fi
fi

# O Job segue por 2 min em segundo plano e some sozinho; a regra encerra em seguida.
if zero 2m; then ok "métrica" "zerando; a regra encerra em alguns minutos"
else fail "métrica" "não foi zerada"; fi
summary
