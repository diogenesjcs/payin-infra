# AGENTS.md

Instruções para agentes de código que trabalham neste repositório.

## O que é este repositório

Infraestrutura como código do laboratório pay-in: estação de trabalho (F0), plano corporativo (F1) e cluster local (F2 em diante). **As decisões não ficam aqui**, e sim no repositório de arquitetura:

| O quê | Onde |
|---|---|
| ADRs, roadmap, fases | [payin-architecture](https://github.com/diogenesjcs/payin-architecture) (`docs/adr/`, `docs/roadmap.md`) |
| Hosts, portas, nomes, segredos locais | [`docs/conventions.md`](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md) |
| Processo SDD | [`docs/sdd-process.md`](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/sdd-process.md), §11 para este repositório |
| Regras e protocolo de sessão | [`AGENTS.md` da arquitetura](https://github.com/diogenesjcs/payin-architecture/blob/main/AGENTS.md) |
| Princípios deste repositório | [`.specify/memory/constitution.md`](.specify/memory/constitution.md) |
| Comportamento vigente | [`specs/README.md`](specs/README.md) |

## Regras

As regras do `AGENTS.md` da arquitetura valem aqui integralmente. Em resumo:

1. Não citar empresas, empregadores ou projetos reais.
2. Nenhuma ferramenta fora das ADRs. Sem ADR, pare e proponha uma ao usuário.
3. Nomes, hosts e portas vêm das convenções.
4. Versões ficam no código (`mise.toml`, `compose.yaml`, lock files), nunca `latest`.
5. Nenhum segredo no Git, nem cifrado. Segredos locais em `~/.payin/secrets/`.
6. Pedir confirmação antes de mudar a máquina, executar ação `requer:aprovacao`, criar repositórios ou apagar dados.
7. Checklists e aprovações de spec e plano são do usuário.

## Protocolo de sessão

O progresso fica nas issues e milestones de `payin-architecture` no GitHub, em todas as fases ([ADR-0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md)). Este repositório também fica no GitHub.

```bash
gh api repos/diogenesjcs/payin-architecture/milestones --jq '.[] | select(.state=="open") | "\(.title)  aberto=\(.open_issues)"'
gh issue list --repo diogenesjcs/payin-architecture --state open --label tipo:etapa
gh issue view <n> --repo diogenesjcs/payin-architecture --comments
```

Siga o protocolo completo (começar, durante, terminar) do `AGENTS.md` da arquitetura. Cada bloco (issue `tipo:etapa`) é uma feature `specs/NNN-*` neste repositório, com spec, plano, checklist e tarefas num único PR de revisão.

## Ambiente

- Trabalhe dentro do WSL, distro `Ubuntu-24.04`, com o clone em `~/src/payin-infra`.
- Ferramentas de SDD: `specify` (Spec Kit, versão do processo SDD), Claude Code e `gh`.
- Commits em Conventional Commits; uma tarefa = um commit.
