# Implementation Plan: Peças do golden path

**Branch**: `007-golden-path-platform` | **Date**: 2026-12-22 | **Spec**: [spec.md](./spec.md)

**Etapa**: F3.1 ([issue #22](https://github.com/diogenesjcs/payin-architecture/issues/22))

## Summary

O OpenTofu cria projetos, runners e credenciais; o `gitops` recebe o runner de integração, a credencial do registry e o
gerador de aplicações; `ci-templates`, `charts` e `speckit-payin` nascem com testes e tag `v1.0.0`
([research](research.md)).

## Technical Context

**Language/Version**: Bash 5, YAML do GitLab CI, HCL (OpenTofu 1.13.12), templates Helm

**Primary Dependencies**: GitLab CE 19.7, chart do Runner 0.96.0, Spec Kit 1.5.1 ([R1](research.md#r1-versões))

**Storage**: registry e packages do GitLab; cache de CI em pasta dos nós

**Testing**: suíte do `spec-check` e da versão, `helm lint`, kubeconform, `task golden:check`

**Target Platform**: plano corporativo e cluster kind `payin`

**Project Type**: infraestrutura e repositórios de plataforma

**Performance Goals**: `golden:check` em ~1 min

**Constraints**: nenhum segredo no Git; privilégio só no runner `integration`; pico de CI até 4 GiB

**Scale/Scope**: 3 repositórios preenchidos, 1 runner novo, 1 chart, 1 preset, 2 templates de CI

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0006](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0006-gitlab-runner-executor-kubernetes.md) | Runner `integration` com DinD |
| [0007](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0007-cd-gitops-com-argo-cd.md) | Bump do digest no `gitops`, por MR (clarificação) |
| [0008](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0008-empacotamento-com-helm.md) | Chart `service-base` no registry |
| [0012](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0012-autenticacao-entre-servicos.md) | JWT validado no Gateway |
| [0023](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0023-build-de-imagens-jib-ko.md), [0038](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0038-distribuicao-do-jdk.md) | Jib sobre Temurin JRE |
| [0024](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0024-qualidade-e-seguranca-no-pipeline.md) | Ferramentas de qualidade por categoria |
| [0027](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0027-ambientes-branching-e-promocao.md) | Versão, dev automático, hml por MR |
| [0034](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0034-sdd-com-github-spec-kit.md) | Preset e `spec-check` |

Nenhuma ferramenta fora das ADRs.

## Constitution Check

| Princípio | Verificação | Resultado |
|---|---|---|
| I. Tudo como código | Projetos, runners e tokens no OpenTofu | ✔ |
| II. Recriável sem passos manuais | `gitops` volta do espelho; os outros, só depois de espelhados | ⚠ ver abaixo |
| III. Nenhum segredo no Git | Tokens no OpenBao e em variáveis mascaradas | ✔ |
| IV. Versões fixadas | Imagens e templates por tag | ✔ |
| V. Decisões vêm das ADRs | Sem ferramenta nova | ✔ |
| VI. Verificável por comando | `task golden:check` | ✔ |
| VII. Orçamento de recursos | R10, medição no fechamento da F3 | ✔ |

## Complexity Tracking

| Exceção | Por que é necessária | Alternativa mais simples rejeitada |
|---|---|---|
| Repositórios novos sem espelho | Criar repositório público exige aprovação explícita | Criar sem perguntar: contra a regra 7 do AGENTS |
| Runner privilegiado | Testcontainers (ADR-0006) | Socket do host: controle total do Docker |
| Clone do `ci-templates` em cada job | Scripts testáveis | Script dentro do YAML |

**Até os espelhos existirem, `task down:purge` perde `ci-templates`, `charts` e `speckit-payin`.** O `corp.sh purge` avisa.

## Project Structure

```text
payin-infra/
├── tofu/gitlab/{main,golden}.tf       # projetos, runner, tokens, variáveis, espelhos
├── config/projects.yaml               # projetos do GitLab e nome do espelho
├── scripts/{cluster,bootstrap,github-mirror,tofu,golden-check}.sh
└── Taskfile.yml, README.md

ci-templates/  templates/{spec-check,kotlin-service,kotlin-library}.yml, scripts/, tests/
charts/        service-base/, tests/
speckit-payin/ preset.yml, templates/, commands/
gitops/        apps/{gitlab-runner-integration,services}.yaml, values/, services/, environments/
```
