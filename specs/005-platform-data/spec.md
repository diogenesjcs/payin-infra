# Feature Specification: Dados da plataforma no cluster

**Feature Branch**: `005-platform-data`

**Created**: 2026-12-22

**Status**: Entregue (2026-12-22)

**Etapas do roadmap**: F2.1 ([issue #20](https://github.com/diogenesjcs/payin-architecture/issues/20)), bloco da [ADR-0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md)

**Input**: User description: "PostgreSQL (CloudNativePG), Kafka (Strimzi, KRaft) com Apicurio Registry e Valkey no cluster, declarados no gitops; bancos, tópicos e usuários por código; credenciais vindas do OpenBao"

## Clarifications

### Session 2026-12-22

- Q: Em quais ambientes as instâncias de dados nascem neste bloco? → A: Em `payin-dev` e `payin-hml` desde já, como dizem as ADRs: PostgreSQL com 1 primário e 1 réplica nos dois, Kafka com 1 broker em dev e 3 em hml, Apicurio e Valkey nos dois. A memória é medida e tem de ficar abaixo do gatilho de 20 GB do roadmap.
- Q: Como a senha do banco de cada serviço nasce e chega ao PostgreSQL? → A: O OpenTofu gera uma senha aleatória no OpenBao (`kv/<ambiente>/<serviço>/db`); o External Secrets entrega o `Secret`, que o CloudNativePG usa para criar a role, e o mesmo `Secret` é a credencial do serviço. Rotação é um novo apply. Credencial dinâmica fica para a F5.
- Q: Onde o Apicurio Registry guarda os schemas? → A: No PostgreSQL do ambiente, num banco `apicurio` criado por código como qualquer banco de serviço.
- Q: O Apicurio e o Kafka ficam acessíveis fora do cluster? → A: Só o Apicurio (interface e API), atrás do Gateway com login pelo Keycloak (realm `corp`). O Kafka fica só dentro do cluster.
- Q (decidida pelo agente): Com registry nos dois ambientes, qual endereço cada um usa? → A: `schemas.dev.localtest.me` e `schemas.hml.localtest.me`, no padrão `<serviço>.<ambiente>.localtest.me` que os serviços de domínio vão seguir.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Banco de serviço por código (Priority: P1)

Cada ambiente tem um cluster PostgreSQL com 1 primário e 1 réplica, gerido pelo CloudNativePG e
declarado no `gitops`. Um banco de serviço nasce de um commit: o banco, a role e o pooler vêm do Git, e
a senha vem do OpenBao. Ninguém digita senha.

**Why this priority**: todo serviço de domínio (F4) precisa de banco, e o critério de pronto da F2 pede
"um banco de serviço criado por código com credencial vinda do OpenBao".

**Independent Test**: com o cluster no ar, conferir o `Cluster` saudável com 2 instâncias, o banco
`prova` existente e uma conexão com a credencial entregue pelo External Secrets.

**Acceptance Scenarios**:

1. **Given** o cluster da F1 no ar, **When** o Argo CD sincroniza, **Then** `payin-dev` e `payin-hml`
   têm cada um um cluster PostgreSQL saudável com 1 primário e 1 réplica.
2. **Given** um banco de serviço declarado no `gitops`, **When** a sincronização termina, **Then** o
   banco e a role existem, e a senha da role é a de `kv/<ambiente>/<serviço>/db`.
3. **Given** a credencial entregue no namespace, **When** um pod conecta pelo pooler, **Then** a conexão
   é aceita e o pod só enxerga o próprio banco.
4. **Given** uma senha trocada no OpenBao (novo apply), **When** o External Secrets atualiza o
   `Secret`, **Then** a role passa a aceitar só a senha nova.
5. **Given** o primário apagado à mão, **When** o operador reage, **Then** a réplica assume e o
   serviço volta a conectar pelo mesmo endereço.

---

### User Story 2 - Kafka com tópicos e usuários por código (Priority: P1)

Cada ambiente tem um Kafka em modo KRaft (1 broker em dev, 3 em hml), gerido pelo Strimzi. Tópicos e
usuários são CRDs no `gitops`, com a convenção de nomes da ADR-0015. As senhas dos usuários vêm do
OpenBao, como as do banco.

**Why this priority**: a mensageria é a espinha dos serviços de domínio (ADR-0015) e o critério de pronto
pede produção e consumo validados.

**Independent Test**: conferir o `Kafka` pronto, o `KafkaTopic` e o `KafkaUser` de prova, e produzir e
consumir uma mensagem com o usuário de prova.

**Acceptance Scenarios**:

1. **Given** o cluster no ar, **When** o Argo CD sincroniza, **Then** o Kafka de `payin-dev` tem 1
   broker e o de `payin-hml` tem 3, todos prontos, sem ZooKeeper.
2. **Given** um `KafkaTopic` declarado no `gitops`, **When** a sincronização termina, **Then** o tópico
   existe com as partições e a retenção declaradas; em hml, com `min.insync.replicas` 2.
3. **Given** um `KafkaUser` com senha vinda do OpenBao, **When** um cliente autentica com ela, **Then**
   ele produz e consome só nos tópicos que as ACLs permitem.
4. **Given** um cliente sem credencial ou com senha errada, **When** tenta conectar, **Then** é recusado.

---

### User Story 3 - Schemas Avro no Apicurio (Priority: P1)

Cada ambiente tem um Apicurio Registry que guarda os schemas no PostgreSQL do ambiente, com
compatibilidade `BACKWARD` por padrão. A interface e a API ficam em `https://schemas.dev.localtest.me` e
`https://schemas.hml.localtest.me`, com login pelo Keycloak. Clientes dentro do cluster leem schemas sem
credencial e registram com credencial.

**Why this priority**: o critério de pronto pede produção e consumo Avro validados contra o registry
(ADR-0016).

**Independent Test**: um job de prova registra um schema, produz uma mensagem Avro serializada com o
schema do registry e a consome de volta, validada.

**Acceptance Scenarios**:

1. **Given** o cluster no ar, **When** a pessoa abre `https://schemas.dev.localtest.me` no navegador,
   **Then** é levada ao Keycloak e, depois do login, vê o registry com HTTPS válido.
2. **Given** um schema registrado, **When** alguém tenta registrar uma versão incompatível
   (`BACKWARD`), **Then** o registry recusa.
3. **Given** o job de prova, **When** ele produz uma mensagem Avro e a consome, **Then** a mensagem
   consumida é igual à produzida e o id do schema veio do registry.
4. **Given** o Apicurio reiniciado, **When** a pessoa consulta os schemas, **Then** eles continuam lá
   (armazenados no PostgreSQL).
5. **Given** `teste-admin` e `teste-dev` no navegador, **When** cada um entra, **Then** `teste-admin`
   administra e `teste-dev` não altera regras globais.

---

### User Story 4 - Valkey por ambiente (Priority: P2)

Cada ambiente tem um Valkey com senha vinda do OpenBao, para o caminho rápido de idempotência
(ADR-0017).

**Why this priority**: só é usado na F4; entra agora para que a plataforma de dados nasça completa.

**Independent Test**: um pod com a credencial faz `PING` e `SET`/`GET`; sem credencial, é recusado.

**Acceptance Scenarios**:

1. **Given** o cluster no ar, **When** o Argo CD sincroniza, **Then** há um Valkey pronto em cada
   ambiente.
2. **Given** a senha entregue pelo External Secrets, **When** um pod autentica, **Then** `PING` responde
   `PONG`; sem senha, a conexão é recusada.

---

### User Story 5 - Recriação e isolamento continuam valendo (Priority: P2)

Os dados entram sem quebrar o que a F1 garantiu: o cluster recria do zero em menos de 15 minutos, os
ambientes continuam isolados e nenhum segredo vai para o Git.

**Why this priority**: é a garantia de que a plataforma segue recriável e segura com as peças novas.

**Independent Test**: `task cluster:recreate` com todas as aplicações *Synced/Healthy*; um pod de
`payin-dev` não alcança o PostgreSQL de `payin-hml`.

**Acceptance Scenarios**:

1. **Given** o cluster com os dados, **When** a pessoa roda `task cluster:recreate`, **Then** em menos
   de 15 minutos todas as aplicações estão *Synced/Healthy* e o job de prova passa de novo.
2. **Given** um pod em `payin-dev`, **When** ele tenta o PostgreSQL, o Kafka ou o Valkey de `payin-hml`,
   **Then** a conexão não abre.
3. **Given** a memória medida com os dados no ar, **When** comparada ao orçamento, **Then** fica abaixo
   do gatilho de 20 GB do roadmap e é registrada.

---

### Edge Cases

- Cluster recriado: os dados de teste se perdem (volumes do kind); bancos, tópicos, usuários e schemas
  de prova voltam do Git e do job de prova. Dados reais só existem a partir da F4.
- OpenBao fechado ou caminho ausente: o `ExternalSecret` fica com erro, a role ou o usuário não nasce, e
  a aplicação aparece fora de *Healthy*; o `cluster:up` falha mostrando qual.
- Operador ainda instalando as CRDs: as instâncias esperam (ondas e *retry* do Argo CD).
- Memória insuficiente em hml (3 brokers): pods ficam `Pending` pela cota; os valores de cota e de
  recursos são ajustados no plano para caber.
- Job de prova rodado duas vezes: registra o mesmo schema sem nova versão e produz outra mensagem; é
  idempotente no resultado.
- Keycloak fora do ar: o registry continua servindo clientes internos com leitura anônima; a interface
  não abre.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: CloudNativePG MUST gerir um cluster PostgreSQL por ambiente (`payin-dev`, `payin-hml`), com
  1 primário e 1 réplica e um pooler (PgBouncer) para os serviços (ADR-0014).
- **FR-002**: Bancos de serviço MUST ser declarados no `gitops` (banco, role, dono); a senha da role MUST
  vir de `kv/<ambiente>/<serviço>/db`, gerada pelo OpenTofu e entregue pelo External Secrets.
- **FR-003**: Strimzi MUST gerir um Kafka KRaft por ambiente: 1 broker em dev, 3 em hml com
  `min.insync.replicas` 2 (ADR-0015).
- **FR-004**: Tópicos e usuários MUST ser `KafkaTopic` e `KafkaUser` no `gitops`, com nomes
  `payin.<domínio>.<evento>.v<N>`; senhas dos usuários vindas do OpenBao; ACLs por usuário.
- **FR-005**: Apicurio Registry MUST rodar por ambiente com armazenamento no PostgreSQL do ambiente e
  regra global de compatibilidade `BACKWARD` (ADR-0016).
- **FR-006**: Apicurio MUST ser exposto em `https://schemas.<ambiente>.localtest.me` pelo Gateway, com
  login pelo Keycloak (realm `corp`); leitura anônima para clientes do cluster; escrita só autenticada.
- **FR-007**: Valkey MUST rodar por ambiente com senha vinda do OpenBao (ADR-0017).
- **FR-008**: O Kafka, o PostgreSQL e o Valkey MUST ser acessíveis só dentro do próprio namespace (e
  pelos operadores); nada exposto fora do cluster além do Apicurio.
- **FR-009**: As NetworkPolicies dos ambientes MUST continuar *default deny*, com liberações explícitas
  só para o que os dados precisam (operadores, API do Kubernetes, Keycloak para o Apicurio).
- **FR-010**: Um comando MUST rodar a prova ponta a ponta em um ambiente: registrar schema, produzir e
  consumir Avro, conectar no banco e no Valkey com as credenciais do cofre; código 0 só se tudo passar.
- **FR-011**: As versões de CloudNativePG, PostgreSQL, Strimzi, Kafka, Apicurio e Valkey MUST estar
  fixadas no plano e no código, sem `latest`.
- **FR-012**: Nenhum segredo MUST ir para o Git; todas as credenciais de dados vêm do OpenBao.
- **FR-013**: `task cluster:recreate` MUST continuar < 15 min com as aplicações novas *Synced/Healthy*.
- **FR-014**: O README e as convenções MUST registrar endereços, caminhos novos no cofre e como declarar
  um banco, um tópico e um usuário.

### Key Entities

- **Cluster PostgreSQL**: ambiente, instâncias, pooler, bancos.
- **Banco de serviço**: nome, role, caminho da senha no cofre, `Secret` entregue.
- **Kafka**: ambiente, brokers, listener interno, autenticação.
- **Tópico**: nome pela convenção, partições, réplicas, retenção.
- **Usuário Kafka**: nome, caminho da senha no cofre, ACLs.
- **Registry**: ambiente, banco, regra global, endereço, client do Keycloak.
- **Valkey**: ambiente, caminho da senha no cofre.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A prova ponta a ponta passa em `payin-dev` e em `payin-hml` (código 0): Avro produzido e
  consumido com schema do registry, conexão no banco e no Valkey com credencial do cofre.
- **SC-002**: `task cluster:recreate` termina em menos de 15 minutos com todas as aplicações
  *Synced/Healthy*.
- **SC-003**: `https://schemas.dev.localtest.me` responde por HTTPS válido e exige login no Keycloak.
- **SC-004**: Um pod de `payin-dev` não abre conexão com nenhum serviço de dados de `payin-hml`.
- **SC-005**: A memória em repouso com os dados no ar é medida, fica abaixo de 20 GB e é registrada.
- **SC-006**: Nenhuma senha de banco, Kafka ou Valkey aparece no Git, em `docker inspect` ou nas saídas.

## Assumptions

- A F1 está entregue: cluster com Argo CD, External Secrets ligado ao OpenBao (stores `openbao-dev` e
  `openbao-hml`), cert-manager e Gateway.
- O armazenamento padrão do kind (`local-path`) basta para os volumes de teste.
- A imagem do job de prova é construída na estação e carregada no kind; o registry do GitLab para os
  nós vem na F3.

## Out of Scope

- Backups do PostgreSQL para S3 (dependem do S3 local, ADR-0018, adiado para a F4).
- Métricas e alertas de PostgreSQL e Kafka (F2.2).
- Repositório `contracts/events` e o job `schema-check` (F3).
- Credenciais dinâmicas do OpenBao (F5).
- Listener externo do Kafka.
