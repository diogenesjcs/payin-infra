---
description: "Tarefas da feature 006-platform-telemetry"
---

# Tasks: Telemetria da plataforma

**Input**: Design documents from `/specs/006-platform-telemetry/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/cli.md](contracts/cli.md), [quickstart.md](quickstart.md)

**Tests**: cenários do [quickstart](quickstart.md). Uma tarefa = um commit no `payin-infra` ou um MR no `gitops`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: pode rodar em paralelo · **[Story]**: história da spec

---

## Phase 1: Riscos primeiro

- [X] T001 Medir o pré-carregamento com o PostgreSQL (por digest) e o Kafka: reconhecimento pelo containerd e tempo contra o download (research R9). **Sem ganho, parar e consultar a pessoa**
- [X] T002 [P] Confirmar na v0.156.0 os corpos das APIs v2 de painéis, regras e canais e a rota de retenção (research R8)
- [X] T003 [P] Conferir versões do dia e registrar desvios (research R1)

**Checkpoint**: nenhum item "a confirmar" de R8 e R9 em aberto.

---

## Phase 2: Fundação

- [ ] T004 **(não feito, por decisão da pessoa depois do T001; ver notas em research.md)** `cluster/images.list` e pré-carregamento no `scripts/cluster.sh` (FR-012)
- [X] T005 `scripts/cluster.sh`: Mailpit na rede `kind` como `payin-mail`; `payin-ca` em `observability` (research R7)
- [X] T006 [P] `tofu/openbao/telemetry.tf`: senhas de R6; `tofu/keycloak`: retorno do client `signoz`; `teste-externo` em `config/`
- [X] T007 MR: namespace `observability`, store, `ExternalSecret`s e NetworkPolicies, também nos ambientes (research R6, R7)
- [X] T008 MR: `KafkaUser` `otel` nos dois ambientes, só com leitura de metadados (FR-007)

**Checkpoint**: `tofu:apply` com "No changes" na segunda execução; `data:probe` continua passando.

---

## Phase 3: US3 — SigNoz com o login da plataforma (P1)

- [X] T009 [US3] MR: aplicação `signoz` com senha do cofre, limites, *impersonation*, SMTP e sem hook de desinstalação (research R5, R10, R11)
- [X] T010 [US3] MR: API `Backend` no Envoy Gateway; `HTTPRoute`, `Backend`, `BackendTLSPolicy` e `SecurityPolicy` (research R5). O `HTTPRoute` só entra junto com a `SecurityPolicy`
- [X] T011 [US3] `tests/telemetry-probe/login.sh` e US3-1 a US3-4

**Checkpoint**: nenhuma rota até o SigNoz sem login.

---

## Phase 4: US1 — Logs e traces (P1)

- [X] T012 [US1] MR: `otel-gateway` com pipelines, `span_metrics` e amostragem (research R3)
- [X] T013 [US1] MR: `otel-agent` (research R3)
- [X] T014 [P] [US1] `tests/telemetry-probe/` em Go, `scripts/telemetry-probe.sh` e o alvo no `Taskfile.yml`
- [X] T015 [US1] Rodar US1 em dev e hml

## Phase 5: US2 — Redação (P1)

- [X] T016 [US2] MR: `redaction` e `transform` no *gateway* (research R4)
- [X] T017 [US2] Casos sensíveis e inofensivos na prova; rodar US2 em dev e hml

## Phase 6: US5 — Métricas e painéis (P2)

- [X] T018 [US5] MR: `k8s_cluster`, `prometheus` (PostgreSQL) e `kafka_metrics` no *gateway*
- [X] T019 [US5] MR: `telemetry/` com script, `Job`, `CronJob`, retenção e os três painéis (research R8)
- [X] T020 [US5] Rodar US5

## Phase 7: US4 — Alerta (P1)

- [X] T021 [US4] MR: canal e quatro regras em `telemetry/` (depende do T019)
- [X] T022 [US4] `scripts/telemetry-alert-test.sh`, alvo no `Taskfile.yml` e US4

---

## Phase 8: US6 — Recriação e fechamento (P2)

- [X] T023 [US6] `cluster:recreate` duas vezes e as quatro provas (SC-005); medir memória (SC-006)
- [X] T024 [P] [US6] Varredura de segredos (SC-007)
- [ ] T025 **(dispensado pela pessoa em 2026-12-22; ver notas em research.md)** [US6] **Pedir aprovação** e rodar `down:purge` e a subida completa, medida (US6-2)
- [X] T026 [P] README (FR-015)
- [X] T027 [P] `payin-architecture`: convenções §1, §3 e §5, nota na ADR-0019, valores medidos no roadmap
- [ ] T028 Desvios em `research.md`, spec entregue, `specs/README.md`; PR de implementação e login da pessoa no navegador
- [ ] T029 Depois do merge: fechar a #21 e o milestone F2; criar as issues da F3

---

## Dependencies & Execution Order

- T001–T003 → fundação → US3 → US1 → US2; US5 depois de US1; US4 depois do T019; US6 por último.
- US4 é P1, mas vem depois de US5 porque o `Job` de configuração nasce lá.
- A issue #15 (ferramentas fora do diretório) está no milestone F2 e fora desta feature: precisa ser feita ou movida antes do T029.

## Cobertura

| Requisito | Tarefas | Requisito | Tarefas |
|---|---|---|---|
| FR-001 | T013 | FR-009 | T005, T021, T022 |
| FR-002 | T007, T012 | FR-010 | T002, T019 |
| FR-003 | T016, T017 | FR-011 | T014, T017, T022 |
| FR-004 | T012, T015 | FR-012 | T001, T004 |
| FR-005 | T006, T010, T011 | FR-013 | T004, T023 |
| FR-006 | T007, T011 | FR-014 | T003, T006, T009 |
| FR-007 | T008, T018 | FR-015 | T026, T027 |
| FR-008 | T019, T021 | | |

| Critério | Tarefas |
|---|---|
| SC-001, SC-002 | T015, T017 |
| SC-003 | T011, T028 |
| SC-004 | T022 |
| SC-005, SC-006 | T023, T025 |
| SC-007 | T024 |
