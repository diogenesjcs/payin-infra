# Quickstart: Telemetria da plataforma

Cenários da [spec](spec.md). `k` = `kubectl --context kind-payin`.

## US1 e US2 — Logs, traces e redação

```bash
task telemetry:probe ENV=dev      # US1-1, US1-2, US1-3, US2-1, US2-2: código 0
task telemetry:probe ENV=hml
```

## US3 — Acesso

```bash
curl -sS -o /dev/null -w '%{http_code} %{redirect_url}\n' https://signoz.localtest.me/
# US3-1: 302 para https://sso.localtest.me/realms/corp/..., sem -k

bash tests/telemetry-probe/login.sh teste-dev        # US3-2: 200
bash tests/telemetry-probe/login.sh teste-oncall     # 200
bash tests/telemetry-probe/login.sh teste-admin      # 200
bash tests/telemetry-probe/login.sh teste-externo    # US3-3: 403

# US3-4: fechado a partir dos ambientes; só o OTLP abre
for e in dev hml; do for t in signoz:8080 signoz-clickhouse:9000 signoz-otel-collector:4317 otel-gateway:4317; do
  k -n payin-$e run nc-$RANDOM --rm -i --restart=Never --image=busybox:1.37 -- \
    sh -c "nc -z -w 5 ${t%:*}.observability.svc.cluster.local ${t#*:} && echo $t ABERTO || echo $t FECHADO"
done; done                        # FECHADO ×3 e otel-gateway ABERTO, em cada ambiente
```

US3-2 também no navegador da pessoa, em janela anônima.

## US4 — Alerta

```bash
task telemetry:alert-test         # US4-1: e-mail no Mailpit em até 5 min
# US4-2: mudar o limite de uma regra por MR; conferir pela API uma única regra com o valor novo
```

## US5 — Painéis

```bash
k -n observability port-forward svc/signoz 18080:8080 &
curl -sS http://127.0.0.1:18080/api/v2/dashboards | jq -r '.. | .title? // empty' | grep '^payin:' | sort | uniq -c
# US5-1: três painéis, uma vez cada. O Job também executa cada consulta e falha se vier vazia
# US5-2: apagar um painel pela interface; volta em até 15 min
```

## US6 — Recriação e fechamento

```bash
time CONFIRM=payin-cluster task cluster:recreate     # US6-1: < 15 min, duas vezes
# em paralelo, porque não dependem uma da outra:
task data:probe ENV=dev & task data:probe ENV=hml & task telemetry:probe ENV=dev & task telemetry:probe ENV=hml & wait

# US6-2: só com aprovação da pessoa (apaga os volumes do plano corporativo)
task down:purge      # e a sequência do README
```

SC-006: memória pelo mesmo método da F1 (anon + kernel dos cgroups). SC-007: valores lidos do cofre e
procurados no histórico dos dois repositórios, em `docker inspect` e nos logs.
