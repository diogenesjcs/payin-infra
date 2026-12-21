# payin-infra

Infraestrutura como código de um laboratório de pagamentos *pay-in* que roda numa única máquina, com fidelidade corporativa: estação de trabalho, plano corporativo (GitLab, Keycloak, OpenBao) e Kubernetes local.

As decisões de arquitetura, o roadmap e as convenções ficam em [payin-architecture](https://github.com/diogenesjcs/payin-architecture).

## Estado

| Fase | Conteúdo | Estado |
|---|---|---|
| F0 | Estação de trabalho: WSL, ferramentas fixadas, `task doctor` | em andamento |
| F1 | Plano corporativo | — |
| F2+ | Cluster, GitOps, dados, observabilidade | — |

## Requisitos

- Windows 11 com 32 GB de RAM, Docker Desktop com backend WSL2.
- Distro `Ubuntu-24.04` no WSL2 com `.wslconfig` de 24 GB de memória e 8 GB de swap.

## Começar

> As instruções completas, até `task doctor` passar numa distro limpa, são entregues na F0.3 e na F0.4 ([spec 001](specs/)).

```bash
mkdir -p ~/src && cd ~/src
gh repo clone diogenesjcs/payin-infra
cd payin-infra
```

## Como o trabalho é feito

Cada etapa do roadmap é uma feature do [GitHub Spec Kit](https://github.github.com/spec-kit/) em `specs/NNN-*`. Os princípios estão na [constituição](.specify/memory/constitution.md), e o índice do comportamento vigente em [`specs/README.md`](specs/README.md).

## Segredos

Nenhum segredo vai para o Git. Os valores locais ficam em `~/.payin/secrets/` e as variáveis esperadas estão em [`.env.example`](.env.example).
