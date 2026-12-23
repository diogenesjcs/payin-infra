# Tasks: Do git init ao hml

**Input**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md)

**Tests**: [quickstart](quickstart.md)

## Phase 1: US1 — kotlin-commons (P1)

- [ ] T001 [US1] Projetos em `config/projects.yaml`, leitura pública do pacote e CA local no JDK da estação (FR-008)
- [ ] T002 [US1] `money`, com testes de propriedade (FR-001)
- [ ] T003 [US1] `service-starter`, com testes de segurança, log e telemetria por Testcontainers (FR-002)
- [ ] T004 [US1] `gradle-plugin`; confirmar o detekt com JDK 25 (FR-003)
- [ ] T005 [US1] Publicar a v0.1.0 pelo `kotlin-library` e consumir de fora

## Phase 2: US3 — service:new (P1)

- [ ] T006 [US3] `scaffold/kotlin-service/` e `scripts/service-new.sh` (FR-006)
- [ ] T007 [US3] Realm `payin`: escopos e client `golden-demo` (FR-005)

## Phase 3: US2 — hello-kotlin (P1)

- [ ] T008 [US2] Esqueleto pelo `service:new`
- [ ] T009 [US2] `specs/001-hello` por todos os portões (FR-004), com os casos negativos do `spec-check` no MR real (SC-004)
- [ ] T010 [US2] Entrega em dev e promoção para hml
- [ ] T011 [US2] `task golden:hello` (FR-007) nos dois ambientes; digest igual (SC-002)

## Phase 4: Fechamento

- [ ] T012 [US3] Serviço de prova cronometrado do `git init` ao hml e removido (SC-001)
- [ ] T013 Medir memória e pico de CI; README, convenções, roadmap; fechar #22, #23 e o milestone F3 (FR-009)
