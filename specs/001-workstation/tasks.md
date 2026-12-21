---
description: "Tarefas da feature 001-workstation"
---

# Tasks: Estação de trabalho pronta com um comando

**Input**: Design documents from `/specs/001-workstation/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/cli.md](contracts/cli.md), [quickstart.md](quickstart.md)

**Tests**: os testes de cada história são os cenários do [quickstart](quickstart.md), rodados como
comandos (plano: sem framework de teste novo). Cada história termina com a execução deles.

**Organization**: uma fase por história. Uma tarefa = um commit (constituição, fluxo).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: pode rodar em paralelo (arquivos diferentes, sem dependência)
- **[Story]**: história da spec (US1, US2, US3)

---

## Phase 1: Setup

**Purpose**: estrutura e utilitários comuns aos dois scripts

- [X] T001 Criar `scripts/lib/output.sh` com as funções `ok`, `fail`, `section` e `summary` no formato do contrato ([contracts/cli.md](contracts/cli.md#formato-da-saída)), com contagem de itens e de falhas
- [X] T002 [P] Criar `Taskfile.yml` (versão 3) com os alvos `tools` e `doctor` chamando `scripts/bootstrap.sh` e `scripts/doctor.sh`, e a variável `PORTS: "80 443 2222 6443 8443"` com comentário apontando para as convenções §1 (data-model.md `Porta reservada.Porta`)

---

## Phase 2: Foundational

**Purpose**: o arquivo de versões, base de todas as histórias

- [X] T003 Criar `mise.toml` com as versões exatas de [research.md §R1](research.md#r1-versões-fixadas) (data-model.md `Ferramenta fixada.chave` e `Ferramenta fixada.versão`), incluindo `jq`, `uv`, Spec Kit pelo backend `pipx` com tag `v1.5.1`, e Claude Code; `min_version` do mise igual à fixada (FR-001, FR-002)
- [X] T004 Confirmar e fixar a versão estável do `jq` no `mise.toml` com `mise latest jq`, e registrar em research.md §R1 (FR-001)

**Checkpoint**: `mise.toml` sem `latest`, faixa ou valor vazio (SC-005)

---

## Phase 3: User Story 1 — Instalar todas as ferramentas com um comando (P1) 🎯 MVP

**Goal**: `task tools` instala o mise fixado e todas as ferramentas, de forma idempotente

**Independent Test**: cenários US1-1, US1-2, US1-3, SC-005 e atualização automática do [quickstart](quickstart.md#história-1-instalar-com-um-comando)

- [X] T005 [US1] Criar `scripts/bootstrap.sh`: `set -euo pipefail`; `MISE_VERSION` fixado no script (data-model.md `Ferramenta fixada.versão` do mise); instala o mise pelo instalador oficial só se faltar ou divergir; sem `sudo` (FR-004)
- [ ] T006 [US1] Em `scripts/bootstrap.sh`: `mise trust` do repositório e `mise install`, exportando `GITHUB_TOKEN` a partir de `gh auth token` só para esse processo quando houver token, sem gravar nem imprimir (FR-015, FR-016); mensagem clara em falha por limite da API do GitHub
- [ ] T007 [US1] Em `scripts/bootstrap.sh`: acrescentar `eval "$(mise activate bash)"` ao `~/.bashrc` uma única vez (FR-014)
- [ ] T008 [US1] Em `scripts/bootstrap.sh`: mesclar `{"env":{"DISABLE_AUTOUPDATER":"1"}}` em `~/.claude/settings.json` com `jq`, preservando as demais chaves e sem reescrever o arquivo quando o valor já estiver lá (FR-003, FR-014, research R4)
- [ ] T009 [US1] Migração desta estação: depois de T006, remover as cópias manuais da F0.2 (`uv tool uninstall specify-cli`, binário nativo do Claude Code em `~/.local/bin/claude` e seus dados de versão, `uv`/`uvx` em `~/.local/bin`) e registrar o que foi removido no fechamento da issue F0.3 (plano, Migração)
- [ ] T010 [US1] Rodar os cenários US1-1, US1-2 (duas execuções, medir o tempo da segunda), US1-3, SC-005 e atualização automática do quickstart e anotar os resultados para o fechamento da F0.3 (FR-005, SC-002)

**Checkpoint**: verificação da issue F0.3 passa; F0.3 pode ser fechada

---

## Phase 4: User Story 2 — Saber se a estação está pronta (P2)

**Goal**: `task doctor` somente leitura, com um item ✔/✘ por verificação e código de saída correto

**Independent Test**: cenários US2-1 a US2-5 e FR-012 do [quickstart](quickstart.md#história-2-diagnóstico)

- [ ] T011 [US2] Criar `scripts/doctor.sh` com o esqueleto: carrega `scripts/lib/output.sh`, roda os grupos na ordem do contrato, nunca para no primeiro ✘ e sai com 1 se houver falha (FR-010, FR-011); sem rede e sem escrita, com o mise em modo offline (`MISE_OFFLINE=1`) (FR-012, SC-003)
- [ ] T012 [US2] Grupo `config` em `scripts/doctor.sh`: mise na versão de `MISE_VERSION`, lida do `scripts/bootstrap.sh`; ativação no `~/.bashrc`; `DISABLE_AUTOUPDATER=1` nas configurações do Claude Code (data-model.md `Item de diagnóstico.grupo`)
- [ ] T013 [US2] Grupo `versões` em `scripts/doctor.sh`: para cada ferramenta do `mise.toml`, versão instalada e ativa por `mise ls --current --json`, e `command -v <bin>` igual a `mise which <bin>`, com o mapa chave → binário (data-model.md `Ferramenta fixada.binário`, `Ferramenta fixada.versão em execução`); para Spec Kit e Claude Code, comparar também a saída de versão (FR-006)
- [ ] T014 [P] [US2] Grupo `memória` em `scripts/doctor.sh`: `MemTotal` de `/proc/meminfo` em GiB, sem swap, mínimo `max(23, DOCTOR_MIN_MEM_GB)` (FR-007, FR-017)
- [ ] T015 [P] [US2] Grupo `portas` em `scripts/doctor.sh`: lista do Taskfile mais `DOCTOR_EXTRA_PORTS`; distro por `ss -ltnH` (IPv4 e IPv6, qualquer endereço); Windows por `netstat.exe -ano -p TCP` e `-p TCPv6` via interop, com PID; interop indisponível vira ✘ com motivo (FR-008, FR-017; data-model.md `Porta reservada.Porta`)
- [ ] T016 [P] [US2] Grupo `docker` em `scripts/doctor.sh`: `docker info --format '{{.ServerVersion}}'` com limite de 10 s; falha de permissão ou daemon parado vira ✘ com a mensagem (FR-009)
- [ ] T017 [US2] Rodar os cenários US2-1 a US2-5, US2-2b e FR-012 do quickstart; medir o tempo de US2-1 (SC-003) e conferir que cada falha provocada aparece com ✘ e nenhum item saudável com ✘ (SC-004), e que nenhuma linha da saída contém token (FR-016)

**Checkpoint**: `task doctor` passa na distro principal

---

## Phase 5: User Story 3 — Preparar uma máquina limpa só com o README (P3)

**Goal**: o README basta para levar uma distro limpa até `task doctor` passando

**Independent Test**: [quickstart §História 3](quickstart.md#história-3-distro-limpa), com aprovação do usuário

- [ ] T018 [US3] Reescrever `README.md` com o passo a passo da distro limpa: pré-requisitos (F0.1), clone por HTTPS, `scripts/bootstrap.sh` na primeira vez, `exec bash`, `task tools`, `gh auth login` e `gh auth setup-git` como entradas do usuário, `task doctor`; seção de solução de problemas (limite do GitHub, interop, porta ocupada) (FR-013)
- [ ] T019 [US3] Com aprovação do usuário: criar a distro `payin-clean-test`, seguir só o README, registrar o resultado de `task doctor`, remover a distro e conferir que `Ubuntu-24.04` e o Docker continuam funcionando (US3-1, US3-2, SC-001)

**Checkpoint**: critério de pronto da F0 atendido; F0.4 pode ser fechada

---

## Phase 6: Polish

- [ ] T020 [P] Atualizar `specs/README.md` com o status final da feature
- [ ] T021 [P] Atualizar a tabela de estado do `README.md` (F0 concluída) e os valores medidos (disco, tempos) no fechamento das issues

---

## Dependencies & Execution Order

| Fase | Depende de | Libera |
|---|---|---|
| 1 Setup | — | 2 |
| 2 Foundational | 1 | US1, US2 |
| 3 US1 | 2 | US2 (o doctor precisa das ferramentas instaladas para passar), US3 |
| 4 US2 | 2 e US1 | US3 |
| 5 US3 | US1 e US2 | Polish |
| 6 Polish | US3 | — |

Dentro das histórias: T005 → T006 → T007 → T008 → T009 → T010 (mesmo arquivo, exceto T009 e T010).
T011 → T012/T013 → T017; T014, T015 e T016 podem ser escritas em paralelo depois de T011.

## Parallel Example: User Story 2

```text
Depois de T011:
  T014 memória   (scripts/doctor.sh, função própria)
  T015 portas    (scripts/doctor.sh, função própria)
  T016 docker    (scripts/doctor.sh, função própria)
```

## Implementation Strategy

1. **MVP = US1**: com `task tools` funcionando, a F0.3 é fechada.
2. **US2**: `task doctor` na distro principal.
3. **US3**: README e teste em distro limpa; a F0.4 e o milestone F0 são fechados.
4. Cada fase pode ser executada num `/speckit-implement` separado, seguido de revisão do diff.
