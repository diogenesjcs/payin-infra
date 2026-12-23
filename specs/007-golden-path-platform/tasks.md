# Tasks: Peças do golden path

**Input**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/cli.md](contracts/cli.md)

**Tests**: [quickstart](quickstart.md). Uma tarefa = um commit no `payin-infra` ou um MR no GitLab.

## Phase 1: Fundação

- [ ] T001 `config/projects.yaml` e `tofu/gitlab`: projetos, espelhos por existência, credenciais do registry, robô, runner (FR-010, FR-011, FR-013)
- [ ] T002 `scripts/cluster.sh`: alias do registry na rede `kind` (R3)
- [ ] T003 [P] [US5] `scripts/bootstrap.sh`: ferramentas em toda a distro (FR-015)
- [ ] T004 MR no `gitops`: runner `integration`, cache nos nós, credencial do registry (FR-001, FR-010)

## Phase 2: US4 — Preset (P1)

- [ ] T005 [US4] `speckit-payin`: preset, teste no CI e tag `v1.0.0` (FR-012)

## Phase 3: US1 — spec-check (P1)

- [ ] T006 [US1] `ci-templates`: casos de teste do `spec-check`, positivos e negativos
- [ ] T007 [US1] `ci-templates`: script e template `spec-check` (FR-002)

## Phase 4: US3 — Chart (P1)

- [ ] T008 [US3] `charts`: `service-base`, esquema, testes, publicação OCI (FR-007, FR-008)
- [ ] T009 [US3] MR no `gitops`: gerador `services` e JWKS por ambiente (FR-009)

## Phase 5: US2 — Pipeline de serviço (P1)

- [ ] T010 [US2] `ci-templates`: versão semântica com testes (FR-005)
- [ ] T011 [US2] `ci-templates`: templates `kotlin-service` e `kotlin-library`; Sonar e Pact desligados (FR-003, FR-004, FR-006)
- [ ] T012 [US2] `ci-templates`: prova dos dois runners e tag `v1.0.0` (SC-003)

## Phase 6: Fechamento

- [ ] T013 `task golden:check` (FR-016)
- [ ] T014 Pipeline verde obrigatório nos projetos com pipeline (FR-014)
- [ ] T015 [P] Varredura de segredos (SC-005), README, convenções e fechamento da #15 e da #22
