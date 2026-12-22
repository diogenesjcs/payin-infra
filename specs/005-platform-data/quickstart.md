# Quickstart: Dados da plataforma no cluster

Cenários da [spec](spec.md) como comandos. Rodam dentro da distro, em `~/src/payin-infra`, com o
cluster da F1 no ar. `k` = `kubectl --context kind-payin`.

## US1 — Banco de serviço por código

```bash
# US1-1: dois clusters saudáveis, 2 instâncias cada
for e in dev hml; do k -n payin-$e get cluster.postgresql.cnpg.io pg \
  -o jsonpath='{.status.phase} {.status.readyInstances}{"\n"}'; done   # Cluster in healthy state 2

# US1-2: banco e role existem; a senha é a do cofre (a prova conecta com o Secret do cofre)
k -n payin-dev get database.postgresql.cnpg.io prova -o jsonpath='{.status.applied}{"\n"}'   # true
k -n payin-dev get externalsecret db-prova -o jsonpath='{.status.conditions[0].reason}{"\n"}' # SecretSynced

# US1-3: conexão pelo pooler; a role prova não entra no banco apicurio
task data:probe ENV=dev                                  # ✔ banco prova pelo pooler
k -n payin-dev exec pg-1 -c postgres -- psql -U postgres -tAc \
  "select has_database_privilege('prova','apicurio','CONNECT')"   # f

# US1-4: troca de senha
task tofu:apply -- -replace='random_password.data["dev/prova/db"]'
# esperar o refresh do ExternalSecret (≤ 1 min) e rodar a prova de novo
task data:probe ENV=dev                                  # ✔ com a senha nova

# US1-5: failover
P=$(k -n payin-dev get cluster.postgresql.cnpg.io pg -o jsonpath='{.status.currentPrimary}')
k -n payin-dev delete pod "$P"
sleep 60; k -n payin-dev get cluster.postgresql.cnpg.io pg -o jsonpath='{.status.currentPrimary}{"\n"}'  # outro
task data:probe ENV=dev                                  # ✔
```

## US2 — Kafka

```bash
# US2-1: nós e prontidão, sem ZooKeeper
k -n payin-dev get kafkanodepool dual -o jsonpath='{.spec.replicas}{"\n"}'   # 1
k -n payin-hml get kafkanodepool dual -o jsonpath='{.spec.replicas}{"\n"}'   # 3
for e in dev hml; do k -n payin-$e get kafka kafka -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}{"\n"}'; done  # True True
k get pods -A | grep -c zookeeper                                            # 0

# US2-2: tópico com partições e min.insync.replicas
k -n payin-hml get kafkatopic payin.platform.probe.v1 -o jsonpath='{.spec.partitions} {.spec.replicas} {.spec.config.min\.insync\.replicas}{"\n"}'  # 3 3 2

# US2-3 e US2-4: produz e consome com o usuário prova; sem senha é recusado
task data:probe ENV=hml                                  # ✔ mensagem Avro produzida e consumida
k -n payin-dev run kcat-anon --rm -i --restart=Never --image=docker.io/edenhill/kcat:1.7.1 -- \
  -b kafka-kafka-bootstrap:9092 -L                       # erro de autenticação (SASL exigido)
```

## US3 — Schemas no Apicurio

```bash
# US3-1: HTTPS válido e login exigido para escrever (no navegador: redireciona ao Keycloak)
curl -sS -o /dev/null -w '%{http_code}\n' https://schemas.dev.localtest.me/        # 200, sem -k
curl -sS -o /dev/null -w '%{http_code}\n' https://schemas.dev.localtest.me/apis/registry/v3/groups  # 200 (leitura anônima)
curl -sS -o /dev/null -w '%{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{}' \
  https://schemas.dev.localtest.me/apis/registry/v3/groups                         # 401

# US3-2 e US3-3: regra BACKWARD, incompatível recusado, Avro ponta a ponta
task data:probe ENV=dev                                  # ✔ regra, ✔ recusado, ✔ produzida e consumida

# US3-4: persistência
k -n payin-dev rollout restart deploy registry-app && k -n payin-dev rollout status deploy registry-app
curl -sS https://schemas.dev.localtest.me/apis/registry/v3/search/artifacts | jq .count   # ≥ 1

# US3-5: login no navegador (pessoa): teste-admin vê "Global rules" editáveis; teste-dev não
```

## US4 — Valkey

```bash
for e in dev hml; do k -n payin-$e rollout status deploy valkey; done
task data:probe ENV=dev                                  # ✔ valkey PING/SET/GET
k -n payin-dev run vk-anon --rm -i --restart=Never --image=docker.io/valkey/valkey:9.2.2 -- \
  valkey-cli -h valkey PING                              # NOAUTH
```

## US5 — Recriação, isolamento, memória, segredos

```bash
# US5-1 / SC-002
time CONFIRM=payin-cluster task cluster:recreate          # < 15 min, todas Synced/Healthy
task data:probe ENV=dev && task data:probe ENV=hml

# US5-2 / SC-004: de payin-dev para os dados de payin-hml
for t in pg-rw.payin-hml:5432 kafka-kafka-bootstrap.payin-hml:9092 valkey.payin-hml:6379; do
  k -n payin-dev run nc-$RANDOM --rm -i --restart=Never --image=busybox:1.37 -- \
    sh -c "nc -z -w 5 ${t%:*}.svc.cluster.local ${t#*:} && echo ABERTO || echo FECHADO"
done                                                      # FECHADO ×3

# US5-3 / SC-005: memória (mesmo método da F1: anon + kernel dos cgroups dos contêineres)
docker stats --no-stream --format '{{.Name}} {{.MemUsage}}'

# SC-006: nenhuma senha de dados no Git nem nas saídas
# (valores lidos do cofre e procurados no histórico do payin-infra, do payin-gitops, em docker inspect e nos logs)
```
