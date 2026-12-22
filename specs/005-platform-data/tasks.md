---
description: "Tarefas da feature 005-platform-data"
---

# Tasks: Dados da plataforma no cluster

**Input**: Design documents from `/specs/005-platform-data/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/cli.md](contracts/cli.md), [quickstart.md](quickstart.md)

**Tests**: os testes de cada história são os cenários do [quickstart](quickstart.md), rodados como
comandos. Cada história termina com a execução deles.

**Organization**: uma fase por história. Uma tarefa = um commit no `payin-infra` ou um MR no `gitops`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: pode rodar em paralelo (arquivos diferentes, sem dependência)
- **[Story]**: história da spec (US1 a US5)

---

## Phase 1: Setup

**Purpose**: versões conferidas e segredos no cofre

- [ ] T001 Conferir as versões de R1 no dia (patch mais recente da 19 do PostgreSQL e seu digest) e registrar desvios em `research.md`
- [ ] T002 Em `tofu/openbao`: provider `hashicorp/random` (lock), `data.tf` com `random_password` e os caminhos `kv/<amb>/{prova/db,apicurio/db,prova/kafka,valkey,ca}` para dev e hml (research R3–R6; data-model `Caminhos novos`)
- [ ] T003 [P] Em `tofu/keycloak`: clients `apicurio-ui` (público, PKCE, redirects dos dois hosts) e `apicurio-api` (bearer), scope `groups` e *audience mapper* (research R5)

**Checkpoint**: `task tofu:apply` com "No changes" na segunda execução; os 10 caminhos existem no cofre.

---

## Phase 2: Foundational

**Purpose**: operadores, borda e rede, antes de qualquer instância

- [ ] T004 MR no `gitops`: Applications `cnpg` e `strimzi` (onda 0) com `values/cnpg.yaml` e `values/strimzi.yaml` (`watchNamespaces`) (research R2)
- [ ] T005 MR no `gitops`: Application `apicurio-operator` com `platform/apicurio-operator/kustomization.yaml` (manifesto 3.4.1 por URL, namespace `apicurio-system`, namespaces vigiados) (research R2)
- [ ] T006 MR no `gitops`: listeners `*.dev.localtest.me` e `*.hml.localtest.me` com certificados no `Gateway` (research R8)
- [ ] T007 MR no `gitops`: políticas `allow-apiserver`, `allow-from-operators`, `allow-registry-egress` nos dois ambientes; quota de `payin-hml` 8Gi/12Gi (research R7, R10)
- [ ] T008 MR no `gitops`: saúde Lua de `ApicurioRegistry3` e `Database` em `values/argocd.yaml`; Applications `data-dev` e `data-hml` (onda 2) apontando para `data/payin-<amb>/` (research R2, R11)

**Checkpoint**: três operadores *Healthy*; `curl https://x.dev.localtest.me` chega ao Envoy (404) com certificado válido; isolamento da F1.3 (US3-4) continua passando.

---

## Phase 3: User Story 1 - Banco de serviço por código (Priority: P1) 🎯 MVP

**Goal**: PostgreSQL por ambiente, bancos `prova` e `apicurio` com senha do cofre.

- [ ] T009 [US1] MR no `gitops`: `ExternalSecret`s `db-prova` e `db-apicurio`, `Cluster` `pg` (2 instâncias, imagem por digest, roles gerenciadas), `Database`s e `Pooler` em `data/payin-dev/` e `data/payin-hml/` (research R3)
- [ ] T010 [US1] Rodar US1-1, US1-2 e US1-5 do quickstart (US1-3 e US1-4 esperam a prova, T019)

**Checkpoint**: dois clusters saudáveis com os bancos aplicados.

---

## Phase 4: User Story 2 - Kafka com tópicos e usuários por código (Priority: P1)

**Goal**: Kafka KRaft por ambiente com tópico e usuário de prova.

- [ ] T011 [US2] MR no `gitops`: `Kafka` e `KafkaNodePool` (1 e 3 nós), `ExternalSecret` `kafka-prova`, `KafkaUser` `prova` com ACLs e `KafkaTopic` `payin.platform.probe.v1` nos dois ambientes (research R4)
- [ ] T012 [US2] Rodar US2-1, US2-2 e US2-4 do quickstart

**Checkpoint**: `Kafka` *Ready* nos dois ambientes; cliente sem credencial recusado.

---

## Phase 5: User Story 3 - Schemas Avro no Apicurio (Priority: P1)

**Goal**: registry por ambiente com login e regra `BACKWARD`.

- [ ] T013 [US3] MR no `gitops`: `ExternalSecret` `payin-ca`, `ApicurioRegistry3` `registry` (SQL, auth OIDC e Kubernetes, papéis, CA), `HTTPRoute` `schemas.<amb>.localtest.me` e a regra global `BACKWARD` (variável de ambiente ou `Job` *PostSync*) nos dois ambientes (research R5)
- [ ] T014 [US3] Rodar US3-1 e US3-4 do quickstart; pedir à pessoa o login de US3-5 no navegador

**Checkpoint**: registry responde por HTTPS válido; escrita anônima recusada.

---

## Phase 6: User Story 4 - Valkey por ambiente (Priority: P2)

- [ ] T015 [US4] MR no `gitops`: `ExternalSecret` `valkey-users` e Application do chart Valkey com auth em cada `data/payin-<amb>/` (research R6)
- [ ] T016 [US4] Rodar o cenário anônimo de US4 do quickstart

---

## Phase 7: Prova ponta a ponta (US1–US4)

- [ ] T017 [P] Criar `tests/data-probe/` (Go: registry v3, Avro, franz-go SCRAM, pgx, valkey-go; Dockerfile multi-stage) com a saída do contrato (research R9)
- [ ] T018 Criar `tests/data-probe/job.yaml`, `scripts/data-probe.sh` e o alvo `data:probe ENV=` no `Taskfile.yml` (contracts/cli.md)
- [ ] T019 Rodar `task data:probe` em dev e hml; US1-3, US1-4, US2-3, US3-2, US3-3 e US4 do quickstart

**Checkpoint**: SC-001 nos dois ambientes.

---

## Phase 8: User Story 5 - Recriação e isolamento (Priority: P2)

- [ ] T020 [US5] `CONFIRM=payin-cluster task cluster:recreate` e prova nos dois ambientes (US5-1, SC-002); ajustar tempos de espera do `cluster.sh` se preciso
- [ ] T021 [US5] Rodar US5-2 (isolamento) e medir a memória (US5-3, SC-005)
- [ ] T022 [US5] Varredura SC-006: senhas de dados lidas do cofre e procuradas no histórico do `payin-infra` e do `payin-gitops`, em `docker inspect` e nos logs do OpenTofu

---

## Phase 9: Polish

- [ ] T023 [P] README: endereços dos registries, como declarar banco, tópico e usuário, rotação de senha, `data:probe` (FR-014)
- [ ] T024 [P] `payin-architecture`: convenções §1 (`schemas.<amb>.localtest.me`, listeners por ambiente), §3 (namespaces dos operadores) e §5 (caminhos novos); valores medidos no roadmap
- [ ] T025 Marcar as tarefas, registrar desvios em `research.md` › *Notas da implementação*, spec como entregue, linha da 005 em `specs/README.md`; PR de implementação

---

## Dependencies & Execution Order

- Setup (T001–T003) → Foundational (T004–T008) → histórias.
- US1 (T009) antes de US3 (T013): o Apicurio guarda no PostgreSQL.
- US2, US4 independentes entre si depois da fase 2.
- Prova (T017–T019) depois de US1–US4; T017 pode começar em paralelo desde o início.
- US5 e Polish por último.
