# Data Model: Telemetria da plataforma

`<amb>` é `dev` ou `hml`.

## Coletores

| Campo | Coletor de nó | Coletor central |
|---|---|---|
| Recurso | `DaemonSet` `otel-agent` | `Deployment` `otel-gateway`, 1 réplica |
| Endereço | — | `otel-gateway.observability:4317` (gRPC), `:4318` (HTTP) |
| Destino | coletor central | coletor do SigNoz, OTLP |

## Atributos obrigatórios

| Atributo | Origem |
|---|---|
| `k8s.namespace.name`, `k8s.pod.name`, `k8s.container.name`, `k8s.node.name` | `k8sattributes` |
| `deployment.environment.name` | rótulo `payin.io/environment` do namespace |
| `service.name` | aplicação; na falta, `app.kubernetes.io/name` |
| `trace_id`, `span_id` | corpo JSON do log |

## Regra de redação

| Tipo | Quando | Resultado |
|---|---|---|
| PAN | sempre, com ou sem separador | `****` |
| CPF, CNPJ com pontuação | sempre | `****` |
| CPF, CNPJ sem pontuação | chave indica documento | `****` |
| JWT, `Bearer …` | sempre | `****` |
| Chaves `authorization`, `token`, `secret`, `password`, `cookie` | sempre | valor `****` |

## Amostragem

| Política | Guarda |
|---|---|
| Erro | 100% |
| Duração > 1 s | 100% |
| Demais | 20% |

## Painéis e regras

Identidade pelo nome, com prefixo `payin:`. Objetos sem o prefixo não são tocados.

| Painel | Conteúdo |
|---|---|
| `payin: cluster` | CPU, memória e disco por nó e pod; reinícios |
| `payin: postgresql` | conexões, tamanho, atraso da réplica |
| `payin: kafka` | brokers, partições, atraso de consumo |

| Regra | Condição | Severidade |
|---|---|---|
| `payin: prova de alerta` | métrica `payin_alert_test` > 0 | info |
| `payin: nó sem memória` | uso > 90% por 5 min | critical |
| `payin: réplica do PostgreSQL atrasada` | atraso > 60 s por 5 min | warning |
| `payin: consumo do Kafka atrasado` | atraso > 1000 por 10 min | warning |

Canal: `payin: e-mail`, para `oncall@payin.test`.

## Caminhos novos no OpenBao

| Caminho | Chaves | Origem | Consumidor |
|---|---|---|---|
| `kv/platform/signoz/clickhouse` | `password` | OpenTofu | ClickHouse, SigNoz e seu coletor |
| `kv/platform/signoz/root` | `password` | OpenTofu | SigNoz |
| `kv/<amb>/otel/kafka` | `password` | OpenTofu | `KafkaUser` `otel` |
| `kv/platform/otel/kafka-<amb>` | `password` | OpenTofu, mesmo valor | coletor central |

## Usuário de teste novo

`teste-externo` no realm `corp`, sem grupos, só para o cenário negativo de US3.
