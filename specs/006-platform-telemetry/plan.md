# Implementation Plan: Telemetria da plataforma

**Branch**: `006-platform-telemetry` | **Date**: 2026-12-22 | **Spec**: [spec.md](./spec.md)

**Etapa**: F2.2 ([issue #21](https://github.com/diogenesjcs/payin-architecture/issues/21)); fecha a F2

## Summary

O SigNoz e dois níveis de OTel Collector entram no `gitops`, no namespace `observability`
([R2](research.md#r2-topologia)). O coletor de nó lê logs e métricas; o central recebe OTLP, redige dados
sensíveis, calcula métricas de chamadas, amostra traces e exporta ([R3](research.md#r3-pipelines),
[R4](research.md#r4-redação)). O Envoy Gateway exige Keycloak e grupo na frente do SigNoz
([R5](research.md#r5-acesso-ao-signoz)). Um `Job` aplica painéis, regras, canal e retenção a partir do Git
([R8](research.md#r8-painéis-regras-e-retenção-como-código)). O `cluster.sh` pré-carrega imagens e liga o
Mailpit à rede do cluster ([R7](research.md#r7-rede), [R9](research.md#r9-pré-carregamento-de-imagens)).

## Technical Context

**Language/Version**: Bash 5, Taskfile v3, HCL (OpenTofu 1.13.12), YAML (Helm values, kustomize), Go (prova), Python 3 (configuração do SigNoz, só biblioteca padrão)

**Primary Dependencies**: chart SigNoz 1.1.2, chart OTel Collector 0.185.0, coletores 0.167.0 ([R1](research.md#r1-versões))

**Storage**: ClickHouse e SQLite em volumes `local-path` (descartados na recriação)

**Testing**: [quickstart.md](quickstart.md), `task telemetry:probe`, `task telemetry:alert-test`; login final no navegador da pessoa

**Target Platform**: cluster kind `payin` (WSL 3.x, Docker Desktop)

**Project Type**: repositório de infraestrutura + repositório GitOps

**Performance Goals**: `cluster:recreate` < 15 min; log e trace pesquisáveis em 60 s; e-mail em 5 min

**Constraints**: `gitops` público, sem segredo; SigNoz sem autenticação própria, protegido por Gateway e rede; memória total < 20 GB

**Scale/Scope**: 4 aplicações, 3 coletores de nó e 1 central, 3 painéis, 4 regras de alerta, 6 caminhos novos no cofre, 1 usuário de teste novo

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0019](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0019-observabilidade-opentelemetry-signoz.md) | SigNoz, coletor em dois níveis, redação, amostragem, retenção de 3 dias, Mailpit |
| [0033](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0033-visualizacao-de-negocio-em-tempo-real.md) | Painéis de negócio ficam no Grafana (F4) |
| [0009](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0009-borda-gateway-api-envoy-gateway.md) | `HTTPRoute` e `SecurityPolicy` no Gateway compartilhado |
| [0011](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0011-identidade-com-keycloak.md) | Login e grupos do realm `corp`, feitos no Gateway |
| [0013](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0013-segredos-com-openbao-e-external-secrets.md) | Senhas no OpenBao, entregues pelo External Secrets |
| [0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md) | Versões fixadas |
| [0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md) | Bloco = feature; critério de pronto da F2 |

Nenhuma ferramenta fora das ADRs. No fechamento, a ADR-0019 recebe uma nota datada sobre o login pelo Gateway.

## Consumo de recursos

Acréscimo estimado de ~2,5 GiB, total de ~13 GiB ([R10](research.md#r10-recursos)). Medição no fechamento (SC-006).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Princípio | Verificação | Resultado |
|---|---|---|
| I. Tudo como código | Painéis, regras, canal e retenção no `gitops` | ✔ |
| II. Recriável sem passos manuais | Recriação e `down:purge` medidos; configuração reaplicada pelo `Job` | ✔ |
| III. Nenhum segredo no Git | Senha padrão do chart substituída pela do cofre | ✔ |
| IV. Versões fixadas no código | Charts e imagens fixados | ✔ |
| V. Decisões vêm das ADRs | ADR-0019; escolhas locais nas clarificações | ✔ |
| VI. Verificável por comando | Duas provas; login também roteirizado | ✔ |
| VII. Orçamento de recursos | Estimativa, limites e medição | ✔ |

Reavaliação após a fase 1: sem mudanças. **Gate aprovado**, com as exceções abaixo.

## Complexity Tracking

| Exceção | Por que é necessária | Alternativa mais simples rejeitada |
|---|---|---|
| SigNoz sem autenticação própria | A edição comunitária não aceita o Keycloak; decisão da pessoa | Login próprio: segundo login e senha compartilhada |
| Dois coletores em série no caminho central | Só o coletor do SigNoz grava no ClickHouse; a ADR-0019 quer o central neutro | Só o do SigNoz: trocar de backend obrigaria a refazer redação e amostragem |
| Senha do Kafka em dois caminhos do cofre | Cada papel do External Secrets lê só o próprio escopo | Dar `kv/<amb>` ao papel de plataforma: alarga o acesso |
| Script Python de configuração | A API do SigNoz é o único meio de provisionar | Provider Terraform: estado fora do cluster descartável |
| Mailpit na rede `kind` | O alerta sai do cluster por SMTP | Publicar 1025 no host: expõe uma porta |

## Project Structure

### Documentation (this feature)

```text
specs/006-platform-telemetry/
├── spec.md, plan.md, research.md, data-model.md, quickstart.md, tasks.md
├── contracts/cli.md
└── checklists/{requirements,operations}.md
```

### Source Code

```text
payin-infra/
├── cluster/images.list             # imagens pré-carregadas
├── scripts/cluster.sh              # + pré-carregamento, Mailpit na rede kind, payin-ca em observability
├── scripts/telemetry-{probe,alert-test}.sh
├── tests/telemetry-probe/          # programa Go, Dockerfile, Job
├── tofu/openbao/telemetry.tf       # senhas novas
├── tofu/keycloak/main.tf           # retorno do client signoz
├── config/{corp-users.yaml,secrets.list}   # + teste-externo
└── Taskfile.yml, README.md

gitops/ (por MR)
├── apps/{signoz,otel-gateway,otel-agent,telemetry-config}.yaml
├── values/{signoz,otel-gateway,otel-agent,envoy-gateway}.yaml
├── platform/observability/         # namespace, segredos, rede, HTTPRoute, SecurityPolicy, Backend
├── platform/external-secrets/openbao-platform.yaml    # + observability
├── telemetry/                      # kustomize: script, painéis, regras, canal
├── data/payin-{dev,hml}/kafka.yaml # + KafkaUser otel
└── environments/payin-{dev,hml}/network-policies.yaml
```

**Structure Decision**: `telemetry/` fica fora de `platform/`, que é lida como diretório simples e não aceita
kustomize (lição da F2.1). Os coletores são aplicações separadas do SigNoz para trocar o backend sem tocá-los.
