# Research: Dados da plataforma no cluster

Consultas feitas em 2026-12-22: releases no GitHub (`gh api repos/<org>/<repo>/releases`), índices dos
charts (`helm search repo --versions`, `helm show values`), o manifesto de instalação do operador do
Apicurio (`operator/install/` na tag) e o código do CloudNativePG (`pkg/versions/versions.go` na tag).

## R1. Versões

| Peça | Versão | Por quê |
|---|---|---|
| CloudNativePG | chart `cnpg/cloudnative-pg` 0.30.0 (operador 1.31.0) | linha atual (minor de 2026-12-10) |
| PostgreSQL | `ghcr.io/cloudnative-pg/postgresql:19.0-202612210809-system-trixie@sha256:9bcb0686d78d4e9cd31e704c30356364d705233284e88c30f219460edf2257bf` | imagem padrão do operador 1.31 (19.0; ainda não há 19.1), build datado mais recente; a major saiu há mais de 30 dias |
| PgBouncer | imagem padrão do operador (`pgbouncer:1.26.1`) | gerida pelo `Pooler`; fixada pelo operador |
| Strimzi | chart `strimzi/strimzi-kafka-operator` 1.4.0 | linha atual (minor de 2026-12-14); API `kafka.strimzi.io/v1` |
| Kafka | 4.4.0 (`quay.io/strimzi/kafka:1.4.0-kafka-4.4.0`) | versão mais nova suportada pela 1.4.0; KRaft só |
| Apicurio Registry | operador 3.4.1 (`operator/install/apicurio-registry-operator-3.4.1.yaml`), app e UI 3.4.1 | linha atual; o operador 3 não tem chart, só manifesto por versão |
| Valkey | chart `valkey/valkey` 1.1.1 (Valkey 9.2.2) | chart oficial do projeto, linha atual |

Nenhuma major com menos de 30 dias entra. As imagens que o operador escolhe (PostgreSQL) são fixadas
por digest no recurso; as demais vêm fixadas pela versão do chart ou do manifesto.

## R2. Onde cada peça roda

| Peça | Namespace | Instalação |
|---|---|---|
| Operador CloudNativePG | `cnpg-system` | Application do chart; vigia todos os namespaces |
| Operador Strimzi | `strimzi-system` | Application do chart com `watchNamespaces: [payin-dev, payin-hml]` |
| Operador Apicurio | `apicurio-system` | Application *kustomize* que lê o manifesto da tag por URL e troca `PLACEHOLDER_NAMESPACE` e `APICURIO_OPERATOR_WATCHED_NAMESPACES` (`payin-dev,payin-hml`) por *patch* |
| Instâncias (`Cluster`, `Kafka`, `ApicurioRegistry3`, Valkey) | `payin-dev`, `payin-hml` | Uma Application `data-<ambiente>` por ambiente, depois dos operadores |

Ondas: operadores na onda 0 junto com a plataforma; `data-dev` e `data-hml` na onda 2, depois de
`environments` (onda 1), porque dependem do namespace, das NetworkPolicies e dos `ClusterSecretStore`.
Rejeitado: instâncias dentro de `environments` (uma falha de dados deixaria o ambiente inteiro fora de
*Healthy*).

## R3. PostgreSQL e bancos por código

- `Cluster` `pg` por ambiente, `instances: 2`, `storage.size: 1Gi` (`standard`, local-path do kind),
  `requests` 100m/256Mi, limite 512Mi, `shared_buffers` 64MB.
- **Roles** em `spec.managed.roles`, cada uma com `passwordSecret` apontando para o `Secret`
  `db-<serviço>` (tipo `kubernetes.io/basic-auth`, chaves `username` e `password`) criado pelo
  External Secrets a partir de `kv/<ambiente>/<serviço>/db`. O operador guarda a `resourceVersion` do
  `Secret` e troca a senha da role quando ela muda (US1-4).
- **Bancos** como recursos `Database` (`postgresql.cnpg.io/v1`), um por serviço, com `owner` igual à
  role do serviço. Neste bloco: `prova` e `apicurio`.
- **Pooler** `pg-pooler-rw` (PgBouncer, `type: rw`, 1 instância, `pool_mode: transaction`). Serviços
  conectam pelo pooler; o Apicurio conecta direto no `pg-rw` (sessão longa, Hibernate).
- Isolamento entre bancos: `REVOKE CONNECT ... FROM PUBLIC` por `Database`
  (`spec.ensure`/*post-init*); cada role só conecta no próprio banco (US1-3).
- Senhas: `random_password` no módulo `tofu/openbao` (provider `hashicorp/random`, novo), gravadas em
  `kv/<ambiente>/<serviço>/db` com `username` e `password`. Rotação:
  `task tofu:apply -- -replace=...` documentado no README. Rejeitado: o operador gerar a senha (foge do
  critério de saída) e credencial dinâmica (F5).

## R4. Kafka

- `Kafka` `kafka` por ambiente, KRaft, com `KafkaNodePool` `dual` (papéis `controller` e `broker`):
  1 réplica em dev, 3 em hml. Armazenamento `persistent-claim` 2Gi por nó.
- Heap `-Xms256m -Xmx512m`, limite de memória 1Gi por nó.
- Configuração: dev com fatores de replicação 1; hml com `default.replication.factor: 3`,
  `min.insync.replicas: 2`, `offsets.topic.replication.factor: 3`.
- Listener único interno `plain` 9092 com autenticação `scram-sha-512`; autorização `simple`
  (ACLs). Sem listener externo (clarificação). Tráfego entre brokers fica no listener de replicação
  do Strimzi (TLS mútuo, gerido pelo operador).
- **Usuários**: `KafkaUser` com `authentication.type: scram-sha-512` e
  `password.valueFrom.secretKeyRef` no `Secret` `kafka-<usuário>` criado pelo External Secrets a
  partir de `kv/<ambiente>/<usuário>/kafka`. ACLs por usuário, por prefixo de tópico.
- **Tópicos**: `KafkaTopic` no `gitops`, nome `payin.<domínio>.<evento>.v<N>`. Neste bloco só o de
  prova, `payin.platform.probe.v1` (3 partições; hml com 3 réplicas).
- Entity Operator (Topic e User) por `Kafka`, com limites de memória baixos.

## R5. Apicurio Registry

- `ApicurioRegistry3` `registry` por ambiente: `app.storage.type: postgresql`, `sql.dataSource` com
  `url` `jdbc:postgresql://pg-rw:5432/apicurio` e `username`/`password` do `Secret` `db-apicurio`.
- Regra global `COMPATIBILITY=BACKWARD`: o CRD não tem campo para regras globais. Primeira opção, a
  conferir na implementação: a propriedade de regra global padrão da 3.4 como variável de ambiente em
  `app.env`. Alternativa: um `Job` *PostSync* do Argo CD na aplicação `data-<ambiente>` que cria a
  regra pela API, se ausente, com o token da própria conta de serviço. Nos dois casos fica no
  `gitops`, não na prova.
- Endereço: `https://schemas.<ambiente>.localtest.me`. Um `HTTPRoute` manda `/apis` para o serviço da
  app e o resto para o da UI; a UI recebe `REGISTRY_API_URL` com o mesmo host (mesma origem, sem CORS).
- **Login de pessoas**: `app.auth` com `authServerUrl` `https://sso.localtest.me/realms/corp`,
  `uiClientId: apicurio-ui` (público, PKCE) e `appClientId: apicurio-api`;
  `anonymousReadsEnabled: true`; `authz` com papéis do token: `admin` = `platform-admins`,
  `developer` = `payin-devs`, `readOnly` = `payin-oncall` (claim `groups`, já emitida pelo scope
  `groups` da F1.2).
- **Clientes do cluster**: `app.auth.kubernetesAuth` com `groupMapping.developerGroups`
  `system:serviceaccounts:<ambiente>`. Um pod do ambiente escreve schemas com o token da própria
  conta de serviço, sem segredo novo. Se a 3.4 não aceitar OIDC e Kubernetes juntos, a alternativa é
  um client `apicurio-probe` *client credentials* no Keycloak, com segredo em `kv/<ambiente>/apicurio/probe`
  (registrar o desvio).
- Confiança na CA local (chamadas ao Keycloak): a CA pública vai para `kv/<ambiente>/ca` (`ca.crt`,
  sem chave) pelo OpenTofu, vira o `Secret` `payin-ca` pelo External Secrets e é montada na app; a
  variável `QUARKUS_TLS_TRUST_STORE_PEM_CERTS` aponta para ela.
- Keycloak: dois clients novos no realm `corp` no módulo `tofu/keycloak`, `apicurio-ui` (redirects dos
  dois hosts) e `apicurio-api` (só *bearer*), com o scope `groups` e um *audience mapper* que põe
  `apicurio-api` nos tokens da UI.

## R6. Valkey

- Chart `valkey/valkey` por ambiente, 1 réplica, sem persistência (cache; a garantia de
  idempotência fica no PostgreSQL, ADR-0017).
- `auth.enabled: true`, `usersExistingSecret: valkey-users`, `aclUsers.default` com
  `~* &* +@all`. O `Secret` `valkey-users` (chave `default`) vem de `kv/<ambiente>/valkey`.

## R7. Rede

As NetworkPolicies da F1 continuam: *default deny*, DNS, mesmo namespace, entrada pelo Gateway.
Acréscimos por ambiente:

| Política | Direção | Para quê |
|---|---|---|
| `allow-apiserver` | saída TCP 6443 | instance manager do CloudNativePG, Entity Operator do Strimzi e TokenReview do Apicurio falam com a API |
| `allow-from-operators` | entrada de `cnpg-system` e `strimzi-system` | operadores consultam o status das instâncias e administram o Kafka |
| `allow-registry-egress` | saída TCP 443 fora das redes do cluster (`0.0.0.0/0` menos `10.244.0.0/16` e `10.96.0.0/12`), só pods do Apicurio | chamadas ao Keycloak pela borda corporativa |

A saída para fora exclui as redes de pods e de serviços, então um ambiente continua sem alcançar o
outro (US5-2). Rejeitado: `ipBlock` da rede Docker `kind` (sub-rede escolhida pelo Docker, não fixa).

## R8. Borda

- Envoy Gateway: dois listeners novos no `Gateway` `payin`, `*.dev.localtest.me` e
  `*.hml.localtest.me`, cada um com seu certificado curinga do `ClusterIssuer` `payin-ca` (o curinga
  `*.localtest.me` não cobre dois níveis).
- Traefik: a regra de repasse `^.+\.localtest\.me$` já cobre os nomes novos; nada muda no host.
- DNS: `*.localtest.me` resolve em qualquer profundidade (`getent hosts schemas.dev.localtest.me`).
- Esses listeners também servem os endereços `api.<ambiente>.localtest.me` da F3 (convenções §1).

## R9. Prova ponta a ponta

- Programa em Go (linguagem de serviço das ADRs), em `tests/data-probe/`: registra o schema Avro de
  prova (idempotente), produz uma mensagem serializada com o id do registry, consome de volta e
  compara; conecta no banco `prova` pelo pooler e faz `SELECT 1`; faz `PING`/`SET`/`GET` no Valkey.
  Sai com código ≠0 no primeiro passo que falhar, com uma linha ✔/✘ por passo.
- Bibliotecas: `franz-go` (Kafka, SCRAM), `hamba/avro` (Avro), `pgx` (PostgreSQL), `valkey-go`;
  registry pela API REST v3 do Apicurio.
- Imagem construída por `docker build` (multi-stage, sem toolchain na estação), carregada com
  `kind load docker-image` e executada como `Job` no ambiente com `imagePullPolicy: Never`. O
  registry do GitLab para os nós vem na F3.
- `task data:probe ENV=dev|hml` (script `scripts/data-probe.sh`) constrói, carrega, aplica o `Job`
  (manifesto no `payin-infra`, não no `gitops`: é teste), espera, mostra o log e apaga o `Job`.

## R10. Quotas e memória

| Ambiente | `requests.memory` | `limits.memory` | `pods` |
|---|---|---|---|
| `payin-dev` | 6Gi (sem mudança) | 8Gi (sem mudança) | 40 |
| `payin-hml` | 8Gi | 12Gi | 40 |

Estimativa em repouso (a medir no fechamento):

| Componente | Memória |
|---|---|
| Operadores (CloudNativePG, Strimzi, Apicurio) | ~600 MiB |
| PostgreSQL (4 instâncias, 2 poolers) | ~550 MiB |
| Kafka (1 + 3 nós) | ~2,8 GiB |
| Entity Operators (2) | ~600 MiB |
| Apicurio (app e UI, 2 ambientes) | ~750 MiB |
| Valkey (2) | ~20 MiB |
| **Acréscimo** | **~5,3 GiB** |
| **Total com a F1 (6,5 GiB)** | **~12 GiB**, abaixo do gatilho de 20 GB |

## R11. Saúde no Argo CD

O Argo CD 3.6 traz verificações de saúde para `Cluster` do CloudNativePG e para `Kafka`,
`KafkaTopic` e `KafkaUser`. Para `ApicurioRegistry3` e `Database`, uma customização Lua em
`values/argocd.yaml` lê a condição `Ready` do status. `Pooler` não tem status de saúde: fica
*Healthy* pelo `Deployment` que ele cria.

## Notas da implementação

Desvios do plano encontrados na implementação (2026-12-22):

| Ponto | Plano | Feito | Motivo |
|---|---|---|---|
| Ondas | Operadores na onda 0, dados na 2 | Operadores na onda 2, dados (`data-<amb>`, `valkey-<amb>`) na 3 | O Strimzi cria `RoleBinding`s nos ambientes, que só existem depois de `environments` (onda 1) |
| Pasta do operador Apicurio | `platform/apicurio-operator/` | `operators/apicurio/` | A aplicação `platform` lê `platform/` como diretório simples e tentaria aplicar o `kustomization.yaml` |
| Escrita no registry | Auth Kubernetes pela conta de serviço do pod | Clients *client credentials* `apicurio-probe` (`payin-devs`) e `apicurio-platform` (`platform-admins`), segredos em `config/secrets.list` e `kv/<amb>/apicurio/<conta>` | A documentação da 3.4.1 proíbe OIDC e auth Kubernetes juntos (a alternativa de R5) |
| Regra global `BACKWARD` | Variável de ambiente ou `Job` *PostSync* | `Job` comum `registry-global-rules` na onda 1 | Não existe propriedade de regra global padrão na 3.4.1; o hook *PostSync* falhando prendia as sincronizações seguintes |
| CA no Apicurio | `QUARKUS_TLS_TRUST_STORE_PEM_CERTS` | `JAVA_OPTS_APPEND` com `-Dquarkus.tls.payin-ca.trust-store.pem.certs` e `-Dquarkus.oidc.tls.tls-configuration-name=payin-ca` | O OIDC não usa a configuração TLS padrão, e o nome com hífen numa variável de ambiente é ambíguo |
| Saída para o Keycloak | Política só para pods do Apicurio | Política `allow-sso-egress` para pods com `payin.io/sso=true` (Apicurio, `Job` da regra, prova) | O `Job` da regra e a prova também pedem token ao Keycloak |
| Saída para a API | TCP 6443 | TCP 6443 e `10.96.0.1:443` | Cobre a avaliação antes e depois do DNAT do `Service` `kubernetes` |
| Isolamento entre bancos | `REVOKE CONNECT` por *post-init* | `Database.spec.permissions.connect` com `revoke` para `public` | Campo nativo do CloudNativePG 1.31 |
| Valkey | Dentro de `data-<amb>` | Aplicação `valkey-<amb>` do chart (valores no próprio `Application`) + `ExternalSecret` em `data/payin-<amb>/` | `data-<amb>` é diretório simples; chart pede `Application` própria |
| Rotação | `task tofu:apply -- -replace=...` | `task data:rotate CAMINHO=<amb>/<caminho>` | O `tofu.sh` só aceita nomes de módulo; a rotação ganhou alvo próprio |
| Memória do Apicurio | sem valor | 384Mi/768Mi (app), 32Mi/128Mi (UI) | O padrão do `LimitRange` (512Mi, 500m de CPU) deixava o arranque lento |
| Políticas geradas pelos operadores | Não previstas | `generateNetworkPolicy: false` no Strimzi; `networkPolicy.enabled: false` no app e na UI do Apicurio; `networkPolicyPeers` no listener do Kafka | As políticas que os operadores geram aceitam qualquer origem (listener 9092, Entity Operator, registry) e furavam o isolamento entre ambientes (US5-2) |

MRs no `gitops`: !1 a !15 (operadores, borda, rede, aplicações de dados, PostgreSQL, Kafka, Apicurio e
correções, Valkey, credencial da prova, políticas dos operadores).

**Tempo de recriação:** 718 s e 679 s nas duas recriações com os dados (era 292 s na F1). A maior parte é o download das imagens
novas (Kafka, PostgreSQL, Apicurio) em nós recém-criados; a margem para os 15 min é pequena. O
registry do GitLab como cache dos nós (F3) é o caminho para reduzir.
