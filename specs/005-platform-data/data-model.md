# Data Model: Dados da plataforma no cluster

Entidades da [spec](spec.md#key-entities) com nomes, campos e onde vivem. `<amb>` é `dev` ou `hml`.

## Cluster PostgreSQL

| Campo | Valor |
|---|---|
| Recurso | `Cluster` `pg` em `payin-<amb>` |
| Instâncias | 2 (1 primário, 1 réplica) |
| Serviços | `pg-rw` (primário), `pg-ro` (réplicas), `pg-pooler-rw` (PgBouncer) |
| Volume | 1Gi por instância, `standard` |
| Estados | criando → *Cluster in healthy state*; *failover* volta a saudável com novo primário |

## Banco de serviço

| Campo | Valor |
|---|---|
| Recursos | `Database` `<serviço>` + entrada em `Cluster.spec.managed.roles` |
| Role | `<serviço>`, `login`, dono do banco |
| Senha | `kv/<amb>/<serviço>/db` (`username`, `password`), gerada pelo OpenTofu |
| `Secret` | `db-<serviço>` (`kubernetes.io/basic-auth`), pelo External Secrets |
| Neste bloco | `prova`, `apicurio` |

## Kafka

| Campo | Valor |
|---|---|
| Recursos | `Kafka` `kafka` + `KafkaNodePool` `dual` em `payin-<amb>` |
| Nós | dev 1, hml 3 (controller + broker) |
| Endereço interno | `kafka-kafka-bootstrap:9092`, SCRAM-SHA-512 |
| Estados | *NotReady* → *Ready* |

## Tópico

| Campo | Valor |
|---|---|
| Recurso | `KafkaTopic` com rótulo `strimzi.io/cluster: kafka` |
| Nome | `payin.<domínio>.<evento>.v<N>` |
| Neste bloco | `payin.platform.probe.v1`, 3 partições, réplicas 1 (dev) / 3 (hml), retenção 1 dia |

## Usuário Kafka

| Campo | Valor |
|---|---|
| Recurso | `KafkaUser` `<usuário>` |
| Senha | `kv/<amb>/<usuário>/kafka` (`password`) → `Secret` `kafka-<usuário>` |
| ACLs | por prefixo de tópico e de grupo de consumo |
| Neste bloco | `prova`: lê e escreve `payin.platform.probe.`, grupo `prova` |

## Registry

| Campo | Valor |
|---|---|
| Recurso | `ApicurioRegistry3` `registry` em `payin-<amb>` |
| Armazenamento | banco `apicurio` no `pg-rw` |
| Endereço | `https://schemas.<amb>.localtest.me` (`/apis` → app; `/` → UI) |
| Regra global | `COMPATIBILITY=BACKWARD` |
| Acesso | leitura anônima; pessoas pelo Keycloak (`apicurio-ui`, `apicurio-api`); pods do ambiente pela conta de serviço |

## Valkey

| Campo | Valor |
|---|---|
| Recurso | release `valkey` em `payin-<amb>` |
| Endereço | `valkey:6379` |
| Senha | `kv/<amb>/valkey` (`password`) → `Secret` `valkey-users` (chave `default`) |

## Caminhos novos no OpenBao

| Caminho | Chaves | Origem | Consumidor |
|---|---|---|---|
| `kv/<amb>/prova/db` | `username`, `password` | OpenTofu (`random_password`) | role e prova |
| `kv/<amb>/apicurio/db` | `username`, `password` | OpenTofu | role e Apicurio |
| `kv/<amb>/prova/kafka` | `password` | OpenTofu | `KafkaUser` e prova |
| `kv/<amb>/valkey` | `password` | OpenTofu | Valkey e prova |
| `kv/<amb>/ca` | `ca.crt` (só a parte pública) | OpenTofu, de `~/.payin/ca/` | Apicurio (confiança no Keycloak) |

## Clients novos no Keycloak (realm `corp`)

| Client | Tipo | Uso |
|---|---|---|
| `apicurio-ui` | público, PKCE | login na interface dos dois registries |
| `apicurio-api` | *bearer-only* | audiência dos tokens aceitos pela API |
