# Research: Telemetria da plataforma

Consultas em 2026-12-22: releases no GitHub, `helm show values` e `helm template` do chart do SigNoz,
documentação do SigNoz e do Envoy Gateway, manifestos das distribuições do OTel Collector na tag v0.167.0.
O que não foi executado está marcado **a confirmar** e tem tarefa própria.

## R1. Versões

| Peça | Versão | Observação |
|---|---|---|
| SigNoz | chart `signoz/signoz` 1.1.2 (app v0.156.0) | v0.157.0 saiu em 2026-12-22, ainda sem chart |
| ClickHouse e Keeper | 25.12.5 | versão testada pelo chart |
| Operador do ClickHouse | 0.27.4 | subchart |
| Coletor do SigNoz | v0.166.0 | fixado pelo chart; grava no ClickHouse |
| OTel Collector de nó | `otel/opentelemetry-collector-k8s:0.167.0` | 52 MB; traz `filelog`, `kubeletstats`, `hostmetrics` |
| OTel Collector central | `otel/opentelemetry-collector-contrib:0.167.0` | 116 MB; a distribuição k8s não traz o receptor do Kafka |
| Chart dos coletores | `open-telemetry/opentelemetry-collector` 0.185.0 | |

## R2. Topologia

```text
pods ─stdout─► agent (DaemonSet) ─┐
pods ─OTLP──────────────────────► gateway (1 réplica) ─► coletor do SigNoz ─► ClickHouse
PostgreSQL :9187, Kafka :9092 ◄───┘ (coleta)                                      ▲
pessoa ─► Traefik ─► Envoy (OIDC + grupos) ─► SigNoz ──────────────────────────────┘
```

- Tudo no namespace `observability`. O coletor do SigNoz continua porque só ele grava no ClickHouse;
  o *gateway* da ADR-0019 fica à frente, neutro.
- 1 réplica no *gateway*: a amostragem precisa ver o trace inteiro. Escalar exige balancear por `trace_id`.
- Rejeitado: chart `k8s-infra` do SigNoz (acopla a coleta ao fornecedor, contra a ADR-0019).

## R3. Pipelines

| Nível | Entradas | Tratamento |
|---|---|---|
| agent | `filelog`, `kubeletstats`, `hostmetrics` | `memory_limiter`, `k8sattributes`, `batch`; exclui logs dos coletores e do ClickHouse |
| gateway: logs | OTLP | `memory_limiter` → extrai JSON e `trace_id` → redação → `batch` |
| gateway: traces | OTLP | `memory_limiter` → `k8sattributes` → redação → `span_metrics` e, em paralelo, `tail_sampling` → `batch` |
| gateway: métricas | OTLP, `k8s_cluster`, `prometheus` (PostgreSQL), `kafka_metrics` | `memory_limiter` → `batch` |

O SigNoz calcula as métricas da tela de serviços **depois** da amostragem, então elas subestimam o tráfego
saudável. Por isso o conector `span_metrics` roda antes, e painéis e alertas usam as métricas dele.

## R4. Redação

- Atributos: processador `redaction`, com `allow_all_keys: true`, `redact_all_types: true`,
  `blocked_key_patterns` (`authorization`, `token`, `secret`, `password`, `cookie`) e `blocked_values`.
- A documentação do `redaction` descreve o corpo do log quando ele é um mapa. Para corpo em texto, eventos
  e nome do span, o processador `transform` aplica `replace_pattern` com os mesmos padrões.
- Padrões: PAN por prefixo de bandeira e tamanho, com separadores opcionais; CPF e CNPJ com e sem
  pontuação, incluindo o CNPJ alfanumérico; JWT; `Bearer …`.
- **Limite:** não há validação de Luhn nem de dígito verificador. Um CPF sem pontuação são 11 dígitos
  quaisquer, então só é redigido quando a chave indica documento (`cpf`, `document`, `tax_id`); com pontuação,
  sempre. É defesa adicional: o serviço continua obrigado a não registrar esses dados.
- `summary: silent`, para não revelar o que foi redigido.

## R5. Acesso ao SigNoz

- Comunitária: só SSO com Google; OIDC e SAML exigem licença (documentação de SSO do SigNoz).
- *Impersonation*: `SIGNOZ_IDENTN_IMPERSONATION_ENABLED=true`, com `TOKENIZER` e `APIKEY` em `false`. Exige
  usuário root configurado; a senha dele vem do cofre, embora não seja usada para entrar.
- `SecurityPolicy` do Envoy Gateway no `HTTPRoute`: `oidc` (client `signoz`, já existente no realm) com
  `forwardAccessToken`, `jwt` lendo a claim `groups` e `authorization` com `defaultAction: Deny`.
- O Keycloak usa a CA local: `Backend` para `sso.localtest.me` e `BackendTLSPolicy` com a CA, como na
  documentação do Envoy Gateway. Exige habilitar a API `Backend` em `values/envoy-gateway.yaml`.
- O client `signoz` aceita hoje `https://signoz.localtest.me/*`; passa a aceitar só `/oauth2/callback`.
- Como o SigNoz não confere credencial, a NetworkPolicy só deixa entrar o Envoy, o `Job` de configuração e
  o que o próprio SigNoz usa. As provas usam `kubectl port-forward`.

## R6. Segredos

| Caminho | Campos | Uso |
|---|---|---|
| `kv/platform/signoz/clickhouse` | `password` | `clickhouse.existingSecret`; o chart traz uma senha padrão pública |
| `kv/platform/signoz/root` | `password` | usuário root exigido pelo *impersonation* |
| `kv/platform/signoz/oidc-client-secret` | `value` | já existe; `SecurityPolicy` (chave `client-secret`) |
| `kv/<amb>/otel/kafka` | `password` | `KafkaUser` `otel` |
| `kv/platform/otel/kafka-<amb>` | `password` | a mesma senha, para o *gateway*: o papel `eso-platform` não lê `kv/<amb>` |

O store `openbao-platform` passa a aceitar o namespace `observability`. A CA pública vem de um
`ConfigMap` `payin-ca`, como em `argocd`.

## R7. Rede

| Política | Direção | Para quê |
|---|---|---|
| `observability`: *default deny* + DNS + mesmo namespace | ambas | base |
| `signoz-from-gateway` | Envoy → SigNoz 8080 | interface |
| `otlp-from-environments` | `payin-*` → *gateway* 4317/4318 | entrada de telemetria |
| `allow-otlp-egress` (nos ambientes) | `payin-*` → *gateway* | par da anterior |
| `allow-from-telemetry` (nos ambientes) | *gateway* → PostgreSQL 9187, Kafka 9092 | métricas |
| `collector-egress`, `smtp-egress` | API do Kubernetes e kubelet; Mailpit 1025 | coleta e e-mail |

"Mesmo namespace" vale por componente: o *gateway* recebe dos ambientes e não pode ser ponte até a API do
SigNoz, então só alcança o coletor do SigNoz.

**Mailpit:** está só na rede `payin-corp`. O `cluster.sh` passa a ligá-lo à rede `kind` com o alias
`payin-mail`, como já faz com Traefik e OpenBao. A porta não é publicada no host.

## R8. Painéis, regras e retenção como código

- `Job` `signoz-config` no `gitops`: um script Python (só biblioteca padrão, imagem `python` alpine fixada)
  lê JSONs de um `ConfigMap` e faz criar-ou-atualizar pelo nome nas APIs `/api/v2/dashboards`, `/api/v2/rules` e
  `/api/v2/notification_channels`, e define a retenção.
- O `ConfigMap` tem *hash* no nome (kustomize), e o `Job` usa `Replace=true,Force=true`: conteúdo novo roda de
  novo. Não é hook *PostSync*, que na F2.1 prendia as sincronizações.
- Edição manual só é desfeita na próxima execução do `Job`: um `CronJob` a cada 15 minutos usa o mesmo script.
- Rejeitado: provider Terraform do SigNoz. O estado ficaria fora do cluster, que é descartável, e a API só é
  alcançável por dentro.
- **A confirmar:** formato dos corpos v2 e rota de retenção na v0.156.0.

## R9. Pré-carregamento de imagens

- `cluster/images.list` traz as imagens pesadas (Kafka, PostgreSQL, Apicurio, ClickHouse, SigNoz, coletores).
- O `cluster.sh` baixa na estação as que faltam e as importa nos workers logo depois de criar o cluster, em
  segundo plano, enquanto o Argo CD sobe.
- **A confirmar antes de tudo:** (a) imagem referenciada por digest, como a do PostgreSQL, é reconhecida pelo
  containerd depois da importação; (b) importar é mais rápido que baixar. `kind load` pode falhar com imagem
  multiarquitetura; a alternativa é `docker save --platform linux/amd64` com `ctr images import`.
- Se não houver ganho, o plano volta à pessoa antes de seguir, porque a decisão foi tomada contando com ele.
- Custo: mais disco na estação, a medir.

## R10. Recursos

| Componente | Requests | Limite | Repouso estimado |
|---|---|---|---|
| ClickHouse | 1Gi | 3Gi | ~1,3 GiB |
| Keeper | 128Mi | 512Mi | ~150 MiB |
| Operador do ClickHouse | 64Mi | 256Mi | ~80 MiB |
| SigNoz | 128Mi | 768Mi | ~250 MiB |
| Coletor do SigNoz | 128Mi | 768Mi | ~250 MiB |
| *gateway* | 128Mi | 512Mi | ~200 MiB |
| *agent* (3 nós) | 64Mi | 256Mi | ~300 MiB |
| **Acréscimo** | | | **~2,5 GiB** |
| **Total com a F2.1 (10,6 GiB)** | | | **~13 GiB**, abaixo de 20 GB |

ClickHouse com volume de 5Gi. O limite de memória também vai na configuração do servidor.

## R11. Argo CD

- Ondas: `signoz` na 2; `otel-gateway`, `otel-agent` e `telemetry-config` na 3.
- O chart usa hooks do Helm, que o Argo CD traduz. `hooks.uninstall.enabled: false`, como o próprio chart
  orienta para manifestos renderizados.
- **A confirmar:** a ordem dos hooks e a saúde de `ClickHouseInstallation` (se faltar, customização Lua).

## Notas da implementação

Desvios do plano encontrados na implementação (2026-12-22):

| Ponto | Plano | Feito | Motivo |
|---|---|---|---|
| Pré-carregamento de imagens (R9, FR-012, T004) | `cluster/images.list` importada nos nós | Não foi feito; a pessoa decidiu depois da medição | Importar não é mais rápido: PostgreSQL 27,6 s com `kind load` e 51,5 s com `docker save`, contra 32,0 s baixando direto no nó |
| Tempo de recriação | Download das imagens como causa | `checkpoint_completion_target: "0"` no PostgreSQL | O log do primário mostrou o primeiro *checkpoint* espalhado por 209 s; a réplica só entra depois dele. A nota da spec 005 sobre o download estava errada |
| Chart do coletor | `open-telemetry.github.io` | OCI `ghcr.io/open-telemetry/opentelemetry-helm-charts`, mesma versão 0.185.0 | O endereço resolve para `0.0.0.0` nesta rede (lista de bloqueio de DNS, pelo nome "telemetry") |
| Borda do SigNoz | `platform/observability/` (onda 0) | `telemetry/signoz/`, na aplicação `signoz` | A rota sem o serviço deixava `platform` *Degraded* e prendia as ondas seguintes |
| `signoz` (R11) | Onda 2 | Onda 3, em paralelo com os dados | Sozinho na onda 2, segurava a recriação por cerca de 4 min |
| `telemetry-config` | Onda 3 | Onda 4 | A verificação dos painéis precisa dos coletores e dos dados no ar |
| Operador do ClickHouse | Não previsto | Senha própria em `kv/platform/signoz/clickhouse-operator` | O chart traz uma senha padrão pública também para ele |
| Senha do root do SigNoz | Letras e números | Com símbolo | O SigNoz recusa a configuração sem símbolo e não sobe |
| Agrupamento | Processador `batch` | `sending_queue.batch` no exportador | `batch` está obsoleto na 0.167.0 |
| Redação de texto (R4) | `transform` só em corpo de texto, eventos e nome do span | Também no JSON antes de virar mapa, nos atributos de span e de log e na mensagem de estado | `password=...` dentro de uma mensagem de log JSON escapava; a prova pegou |
| Ordem da redação | Não definida | Valores antes de "chave: valor" | `Authorization: Bearer x` perdia só a palavra `Bearer` e deixava o token |
| Retenção (R8) | Uma rota | `/api/v2/settings/ttl` para logs; `/api/v1/settings/ttl` para traces e métricas | A v2 responde pelos logs seja qual for o tipo pedido |
| Lista de regras (R8) | `/api/v2/rules` | `/api/v3/rules` | A v2 não lista na v0.156.0; rota inexistente devolve HTML com 200, e o script recusa |
| Regras e canal | Canal pelo nome | Canal pelo nome exibido (`payin: e-mail`) | Exigência da API |
| Nome dos painéis | `payin: <nome>` como identidade | Identidade `payin-<nome>`, nome exibido `payin: <nome>` | O nome interno segue o formato DNS-1123 |
| Agrupamento de alertas | Padrão (espera de 30 s, intervalo de 5 min) | 10 s e 1 min | Um alerta que encerrava e voltava dentro de 5 min não gerava aviso nenhum |
| Canal de e-mail | Só o disparo | Também o encerramento (`sendResolved`) | Útil ao plantão, e mostrou os defeitos do teste |
| Atualização do canal | Mesmo corpo da criação | Só `config` | A API recusa `name` e `displayName` no `PUT` com 400 |

Limites conhecidos:

- **Avaliação de alertas:** o SigNoz avalia uma janela que termina cerca de 2 minutos antes de agora. Foi mantido,
  porque evita alarme falso com métrica atrasada.
- **Atraso de consumo do Kafka:** o painel fica vazio enquanto não houver grupo consumidor. Foi provado com um grupo
  temporário (15 de 15 consultas com dados).
- **Falsos positivos da redação:** um número solto com 14 a 16 dígitos e prefixo de cartão é trocado por `****`.

- **Estado das regras depois de um reinício:** a lista de regras responde `inactive` até a primeira avaliação, mesmo com o
  alerta aberto. O `task telemetry:alert-test` usa o histórico da regra.
- **Encerramento exige dado novo:** se a métrica some, a regra continua ativa. O teste zera a métrica por 2 min.

**Recriação com a telemetria (US6-1):** cerca de 770 s com o SigNoz na onda 2 (acompanhamento interrompido; tempo lido do
Argo CD) e 729 s com ele na onda 3. O primeiro *checkpoint* do PostgreSQL caiu de 209 s para menos de 1 s. O que resta é a
fila de imagens: cada nó baixa uma por vez, e uma imagem chegou a esperar 92 s. As quatro provas e o login passaram depois
das duas.

**Recriação do zero (US6-2, T025):** não executada. A pessoa dispensou o `down:purge` em 2026-12-22, depois das duas
recriações do cluster. A subida completa a partir dos volumes vazios foi medida só na F1 (531 s), sem dados nem telemetria.

**Memória:** 12,2 GiB nos contêineres (*anon* + kernel dos cgroups), abaixo dos 20 GB. A máquina de 32 GB fica apertada: o
WSL guarda cache e não devolve ao Windows, que chegou a 1,0 GB livre.

**Certificados sem curinga:** o cluster e o plano corporativo respondem no mesmo IP, e os dois usavam `*.localtest.me`. O
navegador reaproveitava a conexão HTTP/2 de um para falar com o outro, e o login no SigNoz dava 404. O teste por script não
pegava isso. Agora cada lado lista os seus hosts: `cluster-localtest-me` no `gitops` (!30) e os aliases do `compose.yaml` na
borda. Endereço novo no cluster precisa entrar no certificado. Provado com Edge *headless*: `teste-dev` entra e
`teste-externo` recebe 403.

MRs no `gitops`: !16 a !30.
