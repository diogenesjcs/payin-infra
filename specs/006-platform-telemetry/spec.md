# Feature Specification: Telemetria da plataforma

**Feature Branch**: `006-platform-telemetry`

**Created**: 2026-12-22

**Status**: Entregue (2026-12-22)

**Etapas do roadmap**: F2.2 ([issue #21](https://github.com/diogenesjcs/payin-architecture/issues/21)), bloco da [ADR-0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md); fecha a F2

**Input**: User description: "SigNoz com OTel Collector em dois níveis, métricas de cluster, PostgreSQL e Kafka, redação de dados sensíveis, alertas por e-mail local e fechamento da F2"

## Clarifications

### Session 2026-12-22

- Q: A edição comunitária do SigNoz não aceita OIDC/SAML com o Keycloak (exige licença). Como as pessoas entram? → A: O Gateway do cluster exige login no Keycloak antes de repassar ao SigNoz, que roda em modo *impersonation* (sem login próprio). Consequência aceita: quem passa pelo Gateway é administrador no SigNoz, sem identidade individual lá dentro, e o acesso interno depende das NetworkPolicies.
- Q: A recriação do cluster já leva ~700 s de 900 s, e a telemetria soma ~0,9 GB de imagens comprimidas. O que fazer? → A: Pré-carregar as imagens pesadas nos nós a partir do Docker da estação. A meta de 15 minutos não muda.
- Q (decidida pelo agente): Quem pode abrir o SigNoz? → A: Os três grupos do realm `corp` (`payin-devs`, `payin-oncall`, `platform-admins`). Quem não está em nenhum recebe 403.
- Q (decidida pelo agente): Um SigNoz por ambiente? → A: Um só para o cluster, com o ambiente como atributo (`deployment.environment.name`), pelo orçamento de memória e porque a ADR-0019 prevê uma única interface.
- Q (decidida pelo agente): A telemetria sobrevive à recriação do cluster? → A: Não. Painéis, alertas e canais voltam do Git; dados coletados se perdem, como os dados de teste da F2.1.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Logs e traces de um pod pesquisáveis (Priority: P1)

Um pod de um ambiente escreve logs JSON na saída padrão e envia traces por OTLP ao coletor do cluster.
Sem configurar mais nada, a pessoa acha os dois no SigNoz e vai do log ao trace pelo `trace_id`.

**Why this priority**: é critério de pronto da F2, e todo serviço da F3 em diante depende disso.

**Independent Test**: `task telemetry:probe ENV=dev` emite logs e traces com um `trace_id` conhecido e
os encontra pela API do SigNoz.

**Acceptance Scenarios**:

1. **Given** o cluster no ar, **When** um pod de `payin-dev` ou `payin-hml` escreve um log JSON com
   `trace_id`, **Then** o log aparece no SigNoz em até 60 s com namespace, pod, contêiner e ambiente.
2. **Given** um trace com erro enviado por OTLP, **When** consultado pelo `trace_id`, **Then** ele existe
   com os mesmos atributos `k8s.*` e está ligado ao log.
3. **Given** 200 traces saudáveis e rápidos, **When** a amostragem decide, **Then** só uma parte é
   guardada, mas a métrica de chamadas conta os 200; traces com erro ou lentos (> 1 s) ficam todos.

---

### User Story 2 - Dados sensíveis chegam redigidos (Priority: P1)

Se um serviço registrar por engano um cartão, CPF, CNPJ, token ou cabeçalho de autorização, o valor não
chega ao armazenamento.

**Why this priority**: é critério de saída do bloco e requisito de uma plataforma de pagamentos.

**Independent Test**: a prova emite valores fictícios em logs e spans e procura cada um no SigNoz.

**Acceptance Scenarios**:

1. **Given** um log de texto, um log JSON e um span com PAN, CPF, CNPJ, JWT e `Authorization` de teste,
   **When** são consultados, **Then** existem, mas nenhum valor original aparece.
2. **Given** valores inofensivos parecidos (UUID, `trace_id`, data em milissegundos, valor em centavos),
   **When** são consultados, **Then** chegam intactos.

---

### User Story 3 - SigNoz com o login da plataforma (Priority: P1)

A pessoa abre `https://signoz.localtest.me`, entra pelo Keycloak e cai direto no SigNoz, sem segundo login.

**Why this priority**: sem login próprio no SigNoz, esta é a única barreira de acesso.

**Independent Test**: requisição anônima é redirecionada; login de `teste-dev` abre; `teste-externo`,
sem grupo, recebe 403.

**Acceptance Scenarios**:

1. **Given** uma pessoa sem sessão, **When** abre o endereço, **Then** vai ao Keycloak com HTTPS válido.
2. **Given** `teste-dev`, `teste-oncall` ou `teste-admin`, **When** entra, **Then** vê o SigNoz sem outro login.
3. **Given** `teste-externo`, autenticado mas sem grupo, **When** entra, **Then** recebe 403.
4. **Given** um pod de `payin-dev` ou `payin-hml`, **When** tenta a API do SigNoz ou o ClickHouse direto,
   **Then** a conexão não abre.

---

### User Story 4 - Alerta chega ao e-mail local (Priority: P1)

Regras de alerta e o canal de e-mail vêm do Git. Uma condição real dispara e a mensagem chega ao Mailpit.

**Why this priority**: é critério de pronto da F2.

**Independent Test**: `task telemetry:alert-test` provoca a condição e espera o e-mail pela API do Mailpit.

**Acceptance Scenarios**:

1. **Given** as regras do Git aplicadas, **When** a condição de teste ocorre, **Then** o e-mail chega em
   até 5 minutos, com um link para `https://signoz.localtest.me`.
2. **Given** uma regra mudada no Git, **When** o Argo CD sincroniza, **Then** o SigNoz passa a usá-la, sem duplicata.

---

### User Story 5 - Saúde da plataforma em painéis (Priority: P2)

Painéis técnicos versionados mostram nós e pods, PostgreSQL e Kafka dos dois ambientes.

**Why this priority**: dá uso à telemetria antes dos serviços; não bloqueia a F3.

**Independent Test**: cada painel do Git existe no SigNoz e cada consulta sua devolve dados.

**Acceptance Scenarios**:

1. **Given** o cluster no ar, **When** a pessoa abre os painéis, **Then** vê CPU, memória e disco por nó e
   pod; conexões, tamanho e atraso da réplica por PostgreSQL; brokers, partições e atraso de consumo por Kafka.
2. **Given** um painel editado ou apagado à mão, **When** o provisionamento roda, **Then** a versão do Git volta.

---

### User Story 6 - Recriação dentro da meta e fase fechada (Priority: P2)

Com a telemetria, o cluster ainda recria em menos de 15 minutos e o ambiente inteiro volta do zero.

**Why this priority**: mantém a garantia da F1 e fecha a F2.

**Independent Test**: `cluster:recreate` medido e, com aprovação, `down:purge` seguido da subida completa.

**Acceptance Scenarios**:

1. **Given** as imagens já na estação, **When** roda `task cluster:recreate`, **Then** em menos de 15
   minutos tudo está *Synced/Healthy* e as provas de dados e de telemetria passam.
2. **Given** a aprovação da pessoa, **When** roda `down:purge` e a sequência do README, **Then** tudo volta
   sem passo manual novo, e tempo e memória são registrados no roadmap.

---

### Edge Cases

- SigNoz ou ClickHouse fora do ar: os coletores guardam em fila limitada e tentam de novo; ao encher,
  descartam. Os pods de negócio não são afetados.
- Coletor sob pressão de memória: recusa dados novos em vez de ser morto por falta de memória.
- Laço de logs: os logs dos coletores e do ClickHouse não são coletados.
- Mailpit parado: a notificação falha e fica no log do SigNoz; o alerta continua visível na interface.
- Keycloak parado: ninguém novo entra no SigNoz; a coleta continua.
- Imagem ausente na estação durante a recriação: o nó baixa da internet, como hoje; só fica mais lento.
- PAN com separadores (`4111 1111 1111 1111`, `4111-1111-1111-1111`) também é redigido.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Um coletor por nó MUST ler os logs dos pods e as métricas de nó e kubelet, com atributos `k8s.*` e o ambiente (ADR-0019).
- **FR-002**: Um coletor central MUST ser o único ponto de entrada OTLP e o único caminho até o SigNoz.
- **FR-003**: O coletor central MUST redigir PAN, CPF, CNPJ, tokens e `Authorization` em logs (texto e estruturado), spans e eventos, antes de exportar.
- **FR-004**: A amostragem MUST guardar 100% dos traces com erro ou acima de 1 s e 20% dos demais; as métricas de chamadas, erros e duração MUST ser calculadas antes dela.
- **FR-005**: O SigNoz MUST ficar em `https://signoz.localtest.me`, só para pessoas autenticadas no realm `corp` e membros de um dos três grupos.
- **FR-006**: A API do SigNoz, o ClickHouse e o coletor do SigNoz MUST ser inalcançáveis a partir dos ambientes; só o OTLP do coletor central fica aberto a eles.
- **FR-007**: Métricas de cluster, PostgreSQL e Kafka dos dois ambientes MUST ser coletadas; a credencial do Kafka MUST vir do OpenBao e só permitir leitura de metadados.
- **FR-008**: Painéis, regras e canal de e-mail MUST viver no `gitops` e ser aplicados sem passo manual e sem duplicar.
- **FR-009**: Alertas MUST chegar ao Mailpit por SMTP.
- **FR-010**: Retenção MUST ser de 3 dias para logs e traces (ADR-0019) e 7 dias para métricas.
- **FR-011**: `task telemetry:probe ENV=dev|hml` e `task telemetry:alert-test` MUST provar US1, US2 e US4, com código 0 só se tudo passar.
- **FR-012**: `task cluster:up` e `cluster:recreate` MUST pré-carregar as imagens de uma lista versionada; falha nesse passo MUST NOT impedir a subida.
- **FR-013**: `task cluster:recreate` MUST continuar abaixo de 15 minutos.
- **FR-014**: Versões MUST estar fixadas; nenhuma senha padrão de chart MUST ficar em uso.
- **FR-015**: README e convenções MUST registrar namespace, endereço OTLP, caminhos do cofre e como instrumentar um pod, criar painel e criar alerta.

### Key Entities

- **Coletor de nó** e **coletor central**: entradas, tratamento, destino.
- **Regra de redação**: tipo de dado, padrão, onde se aplica.
- **Painel**, **regra de alerta**, **canal**: nome estável, arquivo no Git.
- **Lista de imagens**: referência, nós de destino.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A prova passa em dev e hml: log e trace achados em até 60 s e correlacionados.
- **SC-002**: Zero valores sensíveis de teste encontrados no SigNoz e zero valores inofensivos alterados.
- **SC-003**: Anônimo é redirecionado, membro de grupo entra com um login e pessoa sem grupo recebe 403.
- **SC-004**: O e-mail de alerta chega ao Mailpit em até 5 minutos.
- **SC-005**: `cluster:recreate` abaixo de 15 minutos em duas execuções seguidas, com o ganho do pré-carregamento registrado.
- **SC-006**: Memória em repouso medida, abaixo de 20 GB, e registrada.
- **SC-007**: Nenhum segredo do bloco no Git, em `docker inspect` ou nos logs.

## Assumptions

- F2.1 entregue. O Docker da estação mantém o cache de imagens entre recriações.
- Os dados de teste são fictícios (números de cartão e documentos de teste).

## Out of Scope

- Painéis de negócio (ADR-0033) e SLOs dos serviços (F4); instrumentação de serviços reais (F3).
- Telemetria do plano corporativo (GitLab, Keycloak, OpenBao).
- Papéis individuais dentro do SigNoz (limite aceito na clarificação).
- Cache de registry para os nós (F3).
