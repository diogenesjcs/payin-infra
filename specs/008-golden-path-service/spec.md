# Feature Specification: Do git init ao hml

**Feature Branch**: `008-golden-path-service`

**Created**: 2026-12-22

**Status**: Aprovada (2026-12-22, por delegação)

**Etapas do roadmap**: F3.2 ([issue #23](https://github.com/diogenesjcs/payin-architecture/issues/23)); fecha a F3

**Estende**: `specs/007-golden-path-platform`

**Input**: User description: "kotlin-commons no Package Registry, hello-kotlin pelo processo SDD completo até o hml, criação de serviço por comando e medição do tempo"

## Clarifications

### Session 2026-12-22

Decisões do agente, por delegação da pessoa.

- Q: O filtro de idempotência entra na v0.1 da biblioteca (ADR-0020)? → A: Não. Ele depende de onde a chave é guardada, e isso é definido com o event store (features 4.0 e 4.1).
- Q: Como a estação e o CI leem a biblioteca? → A: O registry de pacotes do `kotlin-commons` aceita leitura sem credencial. O código não tem nada sigiloso, e nenhuma credencial fica na estação.
- Q: O esqueleto de um serviço novo passa pelo `spec-check`? → A: Entra com o rótulo `no-spec`, porque não tem comportamento de negócio. A primeira feature já exige spec.
- Q: Quem aprova os portões do `hello-kotlin`? → A: O agente, por delegação, com o registro no próprio checklist.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Biblioteca comum publicada (Priority: P1)

Um serviço declara a biblioteca e o plugin de convenções e ganha dinheiro em unidades mínimas, segurança, telemetria, `/status` e as tarefas que o pipeline espera.

**Why this priority**: evita copiar configuração entre serviços.

**Independent Test**: um projeto fora do repositório resolve a versão publicada e compila.

**Acceptance Scenarios**:

1. **Given** a v0.1.x publicada, **When** outro projeto a declara, **Then** resolve sem credencial.
2. **Given** dois valores em moedas diferentes, **When** são somados, **Then** a operação falha; estouro também falha.
3. **Given** um serviço com a biblioteca, **When** recebe chamada sem token ou sem o escopo, **Then** responde 401 ou 403 em `application/problem+json`.
4. **Given** uma chamada atendida, **When** o log é escrito, **Then** é JSON com `level`, `trace_id` e `span_id`, e o span chega ao coletor.

---

### User Story 2 - hello-kotlin por todos os portões (Priority: P1)

A primeira feature do `hello-kotlin` tem spec, plano, checklist, tarefas, análise e convergência, e chega a dev e hml pelo pipeline.

**Why this priority**: é critério de pronto da F3.

**Independent Test**: chamar o serviço nos dois ambientes com um token real.

**Acceptance Scenarios**:

1. **Given** o merge na `main`, **When** o pipeline termina, **Then** dev roda a versão nova e há um MR para hml.
2. **Given** o MR de hml aceito, **When** o Argo CD sincroniza, **Then** hml roda **o mesmo digest** de dev.
3. **Given** um token com o escopo, **When** chama `/v1/hello`, **Then** responde 200; sem token, 401; sem o escopo, 403.
4. **Given** essa chamada, **When** consulta o SigNoz pelo `trace_id`, **Then** acha o trace e o log.

---

### User Story 3 - Serviço novo por comando (Priority: P1)

`task service:new NAME=... TEAM=...` cria o projeto, o esqueleto, o Spec Kit com o preset e as pastas do `gitops`.

**Why this priority**: é o que torna o golden path repetível.

**Independent Test**: criar um serviço de prova, cronometrar até o hml e removê-lo.

**Acceptance Scenarios**:

1. **Given** um nome novo, **When** o comando roda e os MRs são aceitos, **Then** o serviço responde no hml em menos de 30 minutos.
2. **Given** um nome inválido ou já usado, **When** o comando roda, **Then** para antes de criar qualquer coisa.
3. **Given** um serviço recém-criado, **When** um MR mexe em `src/` sem spec, **Then** o `spec-check` reprova.

---

### Edge Cases

- Coletor fora do ar: o serviço continua respondendo e descarta spans.
- Keycloak fora do ar na partida: o serviço sobe; a validação busca as chaves na primeira chamada.
- `service:new` interrompido no meio: repetir continua de onde parou.
- Smoke falha em dev: não há promoção para hml.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `kotlin-commons` MUST oferecer dinheiro em unidades mínimas com moeda, sem ponto flutuante (ADR-0021).
- **FR-002**: MUST oferecer segurança por escopo, erros em `problem+json`, log JSON com `trace_id`, exportação OTLP e `/status`.
- **FR-003**: MUST oferecer um plugin Gradle com lint, testes, SBOM e imagem não-root, para o serviço não repetir configuração (ADR-0020).
- **FR-004**: `hello-kotlin` MUST passar por todos os portões da ADR-0034 e usar só templates, chart, lib e preset.
- **FR-005**: O realm `payin` MUST ter um client de demonstração por código, com escopos mínimos.
- **FR-006**: `task service:new` MUST ser repetível e validar a entrada antes de agir.
- **FR-007**: `task golden:hello ENV=dev|hml` MUST provar US2-3 e US2-4.
- **FR-008**: A estação MUST confiar na CA local também no JDK, sem passo manual.
- **FR-009**: Tempo do `git init` ao hml, memória e pico de CI MUST ser medidos e registrados no roadmap.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Serviço novo do `git init` ao hml em menos de 30 minutos, medido.
- **SC-002**: Digest idêntico em dev e hml.
- **SC-003**: `golden:hello` passa nos dois ambientes.
- **SC-004**: O `spec-check` reprova, num MR real, spec ausente, ambiguidade aberta e checklist não aprovado.
- **SC-005**: Memória em repouso abaixo de 20 GB.

## Assumptions

- Feature 007 no ar. Uma única pessoa revisora.

## Out of Scope

- Idempotência, event store e persistência (4.0 e 4.1); template Go (4.2); Pact e Sonar (4.4).
