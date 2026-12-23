# Research: Do git init ao hml

## R1. Versões

| Peça | Versão | Observação |
|---|---|---|
| Spring Boot | 4.2.1 | linha 4.x da ADR-0020 |
| Kotlin | 2.4.21 | a que o Spring Boot 4.2.1 gerencia; a 2.5.0 fica para quando ele adotar |
| Testcontainers, JUnit | 2.0.5, 6.1.3 | gerenciados pelo Spring Boot |
| Kotest, MockK, ArchUnit | 6.3.0, 1.14.13, 1.5.1 | |
| ktlint (plugin / motor) | 15.0.1 / 1.8.0 | |
| detekt | 1.23.8 ou 2.0.0-alpha.8 | **a confirmar** com JDK 25 e Kotlin 2.4 |
| Jib, CycloneDX | 3.5.6, 3.6.1 | |

## R2. `kotlin-commons`

| Módulo | Conteúdo |
|---|---|
| `money` | `Money(minorUnits: Long, currency)`; Kotlin puro |
| `service-starter` | Autoconfiguração do Spring: segurança, erros, log, telemetria, `/status` |
| `gradle-plugin` | `payin.kotlin-service` e `payin.kotlin-library` |

- Uma versão só para os três. Leitura sem credencial pelo endereço Maven do projeto.
- Log: formato estruturado do Spring Boot na saída padrão, com `traceId` e `spanId` renomeados para o padrão das convenções.
- Telemetria: starter OpenTelemetry do Spring Boot; o endereço vem do `OTEL_EXPORTER_OTLP_ENDPOINT` que o chart define.

## R3. `hello-kotlin`

- `GET /v1/hello?name=`, escopo `hello:read`. Sem banco. Client `golden-demo` com `hello:read`; um segundo pedido de token
  sem o escopo prova o 403.

## R4. `service:new`

- Ordem: valida → `config/projects.yaml` → `tofu:apply gitlab` → esqueleto numa branch com MR `no-spec` → MR no `gitops`.
- O esqueleto fica em `scaffold/kotlin-service/` do `payin-infra`.

## R5. Recursos

- Cada serviço: 384 MiB pedidos, 512 MiB de limite. `hello-kotlin` nos dois ambientes soma ~0,8 GiB.
