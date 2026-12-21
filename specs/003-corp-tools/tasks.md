---
description: "Tarefas da feature 003-corp-tools"
---

# Tasks: Ferramentas corporativas configuradas por código

**Input**: Design documents from `/specs/003-corp-tools/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/cli.md](contracts/cli.md), [quickstart.md](quickstart.md)

**Tests**: os testes de cada história são os cenários do [quickstart](quickstart.md), rodados como
comandos. Cada história termina com a execução deles.

**Organization**: uma fase por história. Uma tarefa = um commit (constituição, fluxo).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: pode rodar em paralelo (arquivos diferentes, sem dependência)
- **[Story]**: história da spec (US1, US2, US3)

---

## Phase 1: Setup

**Purpose**: segredos, usuários e o caminho dos segredos até o compose

- [ ] T001 Acrescentar a `scripts/lib/paths.sh` `TOFU_DIR=~/.payin/tofu`, `PURGED_DIR=~/.payin/purged` e a lista dos segredos produzidos; criar `scripts/lib/compose-env.sh` com `compose_env`, que exporta `PAYIN_SECRET_<NOME>` (maiúsculas, `-` → `_`) para cada nome de `config/secrets.list`, sem imprimir valores (data-model.md `Segredo gerado.valor`, `Segredo produzido`; research R1)
- [ ] T002 [P] Acrescentar a `config/secrets.list` os 8 segredos do research R2 e criar `config/corp-users.yaml` com os três usuários de teste (data-model.md `Usuário de teste`)
- [ ] T003 Em `scripts/corp.sh`: chamar `compose_env` antes do `docker compose up`, incluir a porta 2222 no pré-voo e conferir que `ps`, `logs`, `exec` e `down` funcionam sem as variáveis, registrando o resultado no commit (FR-018; research R1)

---

## Phase 2: Foundational

**Purpose**: documentação de arquitetura que a spec exige (FR-021)

- [ ] T004 [P] No `payin-architecture`: nota datada na ADR-0027 (aprovação não obrigatória no GitLab CE; pipeline obrigatório ligado com o pipeline de cada projeto) e convenções §5 com os segredos gerados e produzidos do research R2, `~/.payin/purged/` e `config/corp-users.yaml`

**Checkpoint**: `task secrets:init` cria os 8 segredos novos e `task up:corp` da 002 continua passando

---

## Phase 3: User Story 1 — Ferramentas no ar (P1) 🎯 MVP

**Goal**: `task up:corp` sobe GitLab, Keycloak e OpenBao prontos; `task vault:init` uma vez; cofre aberto a cada subida

**Independent Test**: cenários US1 do quickstart

- [ ] T005 [P] [US1] Criar `openbao/config.hcl` (research R7)
- [ ] T006 [US1] Acrescentar ao `compose.yaml` os serviços `keycloak-db` (segredo com uid 999, `POSTGRES_PASSWORD_FILE`, `pg_isready`, volume `keycloak-db-data`, 256 MB) e `keycloak` (entrypoint `bash -c` que lê os segredos, variáveis `KC_*` do R6, healthcheck por `/dev/tcp` na 9000, `depends_on` saudável, 1 GB) (FR-004, FR-008; data-model.md `Serviço corporativo`)
- [ ] T007 [US1] Acrescentar ao `compose.yaml` o serviço `openbao` (config montada, volume `openbao-data`, healthcheck do R7, 256 MB) (FR-005)
- [ ] T008 [US1] Acrescentar ao `compose.yaml` o serviço `gitlab`: `GITLAB_OMNIBUS_CONFIG` do R3 e do R5 (endereços, proxy, SSH 2222, memória, root e OIDC lidos de `/run/secrets`), CA em `/etc/gitlab/trusted-certs/`, `127.0.0.1:2222:22`, volumes, healthcheck com `start_period` de 600 s, 4 GB (FR-002, FR-003, FR-014, FR-019)
- [ ] T009 [P] [US1] Rotas `gitlab`, `registry`, `sso` e `vault` em `edge/dynamic/routes.yml` e `readTimeout: 600s` no `websecure` de `edge/traefik.yml` (research R13)
- [ ] T010 [US1] Em `scripts/corp.sh`: `CORP_WAIT_TIMEOUT` padrão 900; depois do `--wait`, ler `/v1/sys/seal-status` e abrir o cofre com a chave pela entrada padrão; aviso (sem erro) com o cofre não inicializado; erro com o cofre inicializado e sem chave (FR-007; research R7, R14; spec Edge Cases)
- [ ] T011 [US1] Criar `scripts/vault.sh init` e o alvo `vault:init` (research R7; contrato)
- [ ] T012 [US1] Criar `scripts/corp.sh purge` e o alvo `down:purge`, com confirmação e a pasta de descarte datada (FR-017; research R15; contrato)
- [ ] T013 [US1] Rodar os cenários US1 do quickstart, inclusive FR-008 e FR-019; registrar os resultados (`down:purge` só com aprovação da pessoa)

**Checkpoint**: plano completo no ar, cofre aberto depois de `down`/`up`

---

## Phase 4: User Story 2 — Configuração por código (P2)

**Goal**: `task tofu:apply` aplica três módulos; o segundo apply não tem mudanças

**Independent Test**: cenários US2 do quickstart

- [ ] T014 [US2] Criar `encryption.tf` (pbkdf2 + aes_gcm, `enforced`) e `backend "local" {}` nos três módulos; criar `scripts/tofu.sh plan|apply` com os pré-requisitos do contrato, `init` com o caminho em `~/.payin/tofu/<módulo>/` (700), credenciais exportadas dos arquivos e a ordem keycloak → openbao → gitlab; alvos `tofu:plan` e `tofu:apply` (FR-009; research R8)
- [ ] T015 [US2] Criar `scripts/gitlab-token.sh` e o alvo `gitlab:token`; o `tofu.sh` chama quando o token falta, é recusado ou vence em menos de 30 dias (FR-012; research R9)
- [ ] T016 [US2] Criar `tofu/keycloak/{variables,main}.tf`: realms, grupos, usuários a partir de `config/corp-users.yaml`, escopo `groups`, cinco clients e scopes do realm `payin` (FR-010; research R11)
- [ ] T017 [US2] Criar `tofu/openbao/{variables,main}.tf`: `kv`, `transit`, auth `oidc` com a CA local, papel `default`, políticas e grupos externos, auth `kubernetes`, `kv/platform/<client>/oidc-client-secret` (FR-013; research R12)
- [ ] T018 [US2] Criar `tofu/gitlab/{variables,main}.tf`: grupos, projetos de `platform/`, proteção da `main`, configurações da instância e administradores pré-criados de `platform-admins` (FR-011, FR-015, FR-016; research R5, R10)
- [ ] T019 [US2] Rodar os cenários US2 do quickstart e registrar os resultados

**Checkpoint**: segundo `task tofu:apply` com "No changes" nos três módulos

---

## Phase 5: User Story 3 — Login único (P3)

**Goal**: SSO no GitLab e no OpenBao com as permissões de cada grupo

**Independent Test**: cenários US3 do quickstart

- [ ] T020 [US3] Rodar os cenários US3 por comando; pedir à pessoa o login no navegador (US3-1 a US3-4, OIDC do OpenBao) e registrar os resultados

---

## Phase 6: Polish

- [ ] T021 [P] README: ordem dos comandos do bloco, `vault:init` uma vez, abertura automática só local, login de teste, `down:purge` e `~/.payin/purged/`, solução de problemas (FR-020)
- [ ] T022 Medir SC-004 e SC-005 e registrar os números no PR e na issue
- [ ] T023 [P] Conferir SC-006 (`git ls-files`, `docker inspect`, saídas)
- [ ] T024 Marcar a 003 como entregue em `specs/README.md` e o `Status` da spec

---

## Dependencies & Execution Order

| Fase | Depende de |
|---|---|
| Setup (T001–T003) | 002 entregue |
| Foundational (T004) | — |
| US1 (T005–T013) | T001–T003 |
| US2 (T014–T019) | US1 (plano no ar, cofre inicializado) |
| US3 (T020) | US2 |
| Polish (T021–T024) | US1–US3 |

Dentro das histórias: T005 → T007; T006, T007, T008 em sequência (mesmo arquivo); T009 em paralelo;
T010 → T011 → T012; T014 → T015 → T016 → T017 → T018.

## Parallel Example

```text
Setup:  T002 junto com T001.
US1:    T005 (config.hcl) e T009 (rotas) junto com T006.
Polish: T021 e T023 juntos.
```

## Implementation Strategy

1. **MVP = US1**: as ferramentas no ar já destravam o trabalho manual de inspeção e a F1.3 no que é
   GitLab e OpenBao.
2. **US2**: configuração por código; o critério de recriação (SC-002) depende dela.
3. **US3**: login no navegador pela pessoa, que fecha o bloco.
4. Cada tarefa vira um commit em Conventional Commits; os cenários de cada história rodam antes de
   passar para a próxima.
