# Implementation Plan: Estação de trabalho pronta com um comando

**Branch**: `001-workstation` | **Date**: 2026-12-21 | **Spec**: [spec.md](./spec.md)

**Etapas**: F0.3 (ferramentas fixadas e `task tools`) e F0.4 (`task doctor` e distro limpa)

## Summary

Um `mise.toml` fixa as versões de todas as ferramentas da estação, incluindo as de SDD. Um script
de bootstrap idempotente instala o mise na versão fixada e roda `mise install`; `task tools` chama
esse script. `task doctor` é um script somente leitura que confere versões e binários efetivos,
memória, portas (Windows e distro) e Docker, com saída ✔/✘ por item. O README passa a descrever o
caminho de uma distro limpa até `task doctor` passando. Detalhes em [research.md](research.md).

## Technical Context

**Language/Version**: Bash 5 (scripts), Taskfile v3 (YAML), `mise.toml` (TOML)

**Primary Dependencies**: mise 2026.12.14, task 3.55.0, jq; lista completa em
[research.md §R1](research.md#r1-versões-fixadas)

**Storage**: N/A (arquivos no repositório e `~/.claude/settings.json`)

**Testing**: cenários de aceite como comandos no [quickstart.md](quickstart.md), com falhas
provocadas por variáveis de ambiente ([R8](research.md#r8-como-testar-as-falhas-sem-quebrar-a-estação)).
Sem framework de teste novo.

**Target Platform**: distro `Ubuntu-24.04` no WSL2; Windows 11 com Docker Desktop

**Project Type**: repositório de infraestrutura (scripts e configuração)

**Performance Goals**: `task tools` repetido < 30 s; `task doctor` < 30 s (SC-002, SC-003)

**Constraints**: sem `sudo` nos alvos; sem `latest`; doctor somente leitura; tudo idempotente

**Scale/Scope**: 19 ferramentas, 5 portas, 1 estação; 3 a 4 GB de disco (JDK, Go, Gradle e
Claude Code são os maiores)

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0028](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0028-iac-com-opentofu-e-taskfile.md) | Taskfile como orquestrador; `task doctor` |
| [0034](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0034-sdd-com-github-spec-kit.md) | Spec Kit v1.5.1 e Claude Code na estação |
| [0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md) | Versões no `mise.toml`; doctor compara instalado × fixado |
| [0038](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0038-distribuicao-do-jdk.md) | JDK 25 Temurin |
| 0004, 0005, 0008, 0010, 0013, 0020, 0022, 0025, 0035 | Origem de cada ferramenta da lista ([R1](research.md#r1-versões-fixadas)) |

Nenhuma ferramenta nova fora das ADRs. `jq` é utilitário dos scripts, não componente da plataforma.

## Consumo de recursos

| Recurso | Esperado |
|---|---|
| Memória | Nenhum serviço residente; o doctor roda em segundos |
| Disco | 3 a 4 GB em `~/.local/share/mise` |
| Rede | Download na primeira execução; nada na segunda |

## Migração desta estação

A F0.2 instalou Spec Kit (`uv tool`) e Claude Code (instalador nativo) à mão. Uma tarefa única
remove essas cópias depois que as do mise estiverem instaladas, para o `PATH` resolver as fixadas.
O `uv` instalado à mão em `~/.local/bin` também sai. O doctor acusa qualquer sobra
([R3](research.md#r3-spec-kit-e-claude-code-pelo-mise), [R5](research.md#r5-como-o-task-doctor-confere-a-versão-efetivamente-executada)).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Princípio | Verificação | Resultado |
|---|---|---|
| I. Tudo como código | `mise.toml`, `Taskfile.yml`, `scripts/*.sh` versionados; ajuste do Claude Code feito por script | ✔ |
| II. Recriável sem passos manuais | Bootstrap e `task tools` idempotentes; entradas do usuário listadas no README; teste em distro limpa (US3) | ✔ |
| III. Nenhum segredo no Git | Nenhum segredo nesta feature; `mise.local.toml` no `.gitignore` | ✔ |
| IV. Versões fixadas no código | Versões exatas no `mise.toml` e `MISE_VERSION` no bootstrap; doctor falha em divergência; Claude Code sem atualização automática | ✔ |
| V. Decisões vêm das ADRs | Ferramentas mapeadas para ADRs; JDK pela ADR-0038; portas pelas convenções | ✔ |
| VI. Verificável por comando | Cada cenário da spec tem comando no quickstart | ✔ |
| VII. Orçamento de recursos | Sem consumo residente; disco declarado | ✔ |

Reavaliação após a fase 1 (data model, contrato, quickstart): sem mudanças. **Gate aprovado.**

## Project Structure

### Documentation (this feature)

```text
specs/001-workstation/
├── spec.md
├── plan.md              # este arquivo
├── research.md          # fase 0
├── data-model.md        # fase 1
├── quickstart.md        # fase 1: verificação e cenários de falha
├── contracts/
│   └── cli.md           # contrato de task tools e task doctor
├── checklists/
│   └── requirements.md
└── tasks.md             # /speckit-tasks
```

### Source Code (repository root)

```text
mise.toml                # versões fixadas (FR-001 a FR-003)
Taskfile.yml             # tools, doctor
scripts/
├── bootstrap.sh         # mise fixado, mise install, activate, settings do Claude Code
├── doctor.sh            # verificações somente leitura
└── lib/
    └── output.sh        # funções ✔/✘ e resumo
README.md                # passo a passo da distro limpa (FR-013)
```

**Structure Decision**: scripts em `scripts/`, chamados pelo Taskfile. Os alvos ficam finos e a
lógica pode ser rodada direto pela linha de comando, sem depender do `task`.
