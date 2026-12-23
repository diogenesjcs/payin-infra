# Implementation Plan: Do git init ao hml

**Branch**: `008-golden-path-service` | **Date**: 2026-12-22 | **Spec**: [spec.md](./spec.md)

## Summary

`kotlin-commons` publica biblioteca e plugin; `service:new` gera o esqueleto; `hello-kotlin` nasce dele e entrega a
primeira feature pelo processo completo ([research](research.md)).

## Technical Context

**Language/Version**: Kotlin 2.4.21 sobre JDK 25; Bash; HCL

**Primary Dependencies**: Spring Boot 4.2.1, Gradle 9.9.4 ([R1](research.md#r1-versões))

**Storage**: nenhum

**Testing**: JUnit, Kotest, ArchUnit, Testcontainers; `task golden:hello`

**Target Platform**: `payin-dev` e `payin-hml`

**Project Type**: biblioteca, serviço web e scripts

**Performance Goals**: `git init` ao hml em menos de 30 min

**Constraints**: só templates, chart, lib e preset; memória total < 20 GB

**Scale/Scope**: 2 repositórios novos no GitLab, 1 serviço, 1 comando

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0012](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0012-autenticacao-entre-servicos.md) | Escopos conferidos no serviço |
| [0019](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0019-observabilidade-opentelemetry-signoz.md) | OTLP e log correlacionado |
| [0020](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0020-stack-kotlin-spring-boot.md), [0038](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0038-distribuicao-do-jdk.md) | Stack |
| [0021](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0021-padroes-de-consistencia-de-pagamentos.md) | `Money` em unidades mínimas |
| [0023](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0023-build-de-imagens-jib-ko.md), [0027](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0027-ambientes-branching-e-promocao.md) | Imagem e promoção |
| [0034](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0034-sdd-com-github-spec-kit.md) | Portões do `hello-kotlin` |

## Constitution Check

Todos os sete princípios atendidos: projetos e client por código, segredo do client fora do Git, versões fixadas,
`golden:hello` como prova e memória medida. A exceção dos espelhos é a mesma da 007.

## Project Structure

```text
payin-infra/     scaffold/kotlin-service/, scripts/{service-new,golden-hello}.sh, tofu/keycloak, config/
kotlin-commons/  money/, service-starter/, gradle-plugin/
hello-kotlin/    src/, specs/001-hello/
gitops/          services/hello-kotlin/{dev,hml}/
```
