# Feature Specification: Peças do golden path

**Feature Branch**: `007-golden-path-platform`

**Created**: 2026-12-22

**Status**: Aprovada (2026-12-22, por delegação)

**Etapas do roadmap**: F3.1 ([issue #22](https://github.com/diogenesjcs/payin-architecture/issues/22)), bloco da [ADR-0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md); inclui a [#15](https://github.com/diogenesjcs/payin-architecture/issues/15)

**Input**: User description: "Runner de integração, templates de CI com spec-check, chart service-base, preset payin-base e as credenciais de máquina que ligam GitLab, registry e cluster"

## Clarifications

### Session 2026-12-22

A pessoa pediu para seguir sem pausas e assumir o melhor caminho; todas as respostas são decisões do agente.

- Q: A ADR-0007 prevê commit direto do CI no `gitops` em dev, mas a `main` é protegida contra push. → A: O CI abre um MR e o próprio robô faz o merge em dev; em hml o robô só abre o MR, e uma pessoa faz o merge.
- Q: A ADR-0023 cita base *distroless* e a ADR-0038, posterior, cita Temurin JRE. → A: Vale a ADR-0038.
- Q: Onde fica o cache do CI sem armazenamento de objetos (LocalStack é da F4)? → A: Numa pasta de cada nó. Perde-se na recriação do cluster, e um job em outro nó pode não achar o cache.
- Q: Como um serviço novo entra no cluster? → A: Uma pasta por serviço e ambiente no `gitops`; um gerador do Argo CD cria a aplicação, sem editar `apps/`.
- Q: O rótulo `no-spec` exige outro aprovador (ADR-0034)? → A: O GitLab CE não impõe aprovação. O `spec-check` aceita o rótulo e registra o uso no log do job.
- Q: Os repositórios novos são espelhados no GitHub? → A: O código do espelho vale para todos e só liga quando o repositório existe lá. Criar repositórios públicos continua dependendo de aprovação explícita da pessoa.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - O pipeline barra código sem spec aprovada (Priority: P1)

Um repositório inclui o template da plataforma e ganha o `spec-check`, que decide sem LLM.

**Why this priority**: é critério de pronto da F3 e a garantia do processo SDD.

**Independent Test**: a suíte do `ci-templates` roda o verificador contra repositórios de exemplo.

**Acceptance Scenarios**:

1. **Given** uma branch `NNN-*` com spec, plano, tarefas concluídas, checklists marcados e índice, **When** o `spec-check` roda, **Then** passa.
2. **Given** a mesma branch sem spec, com `[NEEDS CLARIFICATION]`, com tarefa aberta, com checklist não marcado ou fora do índice, **When** roda, **Then** falha e diz o arquivo e o motivo.
3. **Given** um MR que altera a pasta de uma feature já entregue, **When** roda, **Then** falha.
4. **Given** mudança em `src/` numa branch sem número, **When** roda, **Then** falha, exceto com o rótulo `no-spec`.
5. **Given** Spec Kit ou preset em versão diferente da fixada no template, **When** roda, **Then** falha.

---

### User Story 2 - Pipeline de serviço pronto para usar (Priority: P1)

Um serviço Kotlin inclui um arquivo e recebe lint, testes, segurança, imagem, versão, deploy em dev e promoção.

**Why this priority**: sem isso cada serviço montaria seu próprio pipeline.

**Independent Test**: um projeto usa o template com poucas linhas; provado por inteiro na F3.2 com o `hello-kotlin`.

**Acceptance Scenarios**:

1. **Given** um job com a tag `integration`, **When** usa Testcontainers, **Then** sobe contêineres; um job sem a tag não tem acesso a Docker nem privilégio.
2. **Given** um segredo no código, **When** o MR roda, **Then** o pipeline falha.
3. **Given** um merge na `main`, **When** o pipeline termina, **Then** existe uma imagem com tag semântica e SHA, e o digest está no `gitops` de dev.
4. **Given** o mesmo merge, **When** a promoção roda, **Then** há um MR aberto para hml com o mesmo digest.

---

### User Story 3 - Chart base seguro por padrão (Priority: P1)

O serviço declara só valores; o chart aplica rótulos, probes, limites, usuário não-root e a rota com validação de JWT.

**Why this priority**: é como todo serviço chega ao cluster.

**Independent Test**: uma pasta no `gitops` instala o chart publicado, e o Argo CD o deixa *Healthy*.

**Acceptance Scenarios**:

1. **Given** valores mínimos, **When** o chart é renderizado, **Then** todos os recursos têm os rótulos das convenções e o contêiner roda sem root, sem escalada e com raiz só leitura.
2. **Given** um valor inválido ou uma imagem sem digest, **When** é renderizado, **Then** o esquema recusa.
3. **Given** uma pasta nova em `services/<nome>/<ambiente>`, **When** o Argo CD sincroniza, **Then** o serviço sobe com imagem puxada do registry local.

---

### User Story 4 - Preset da organização (Priority: P1)

`specify preset add` instala o `payin-base` e as specs nascem com as seções de pagamentos.

**Why this priority**: leva os padrões de pagamento a todo repositório de serviço.

**Independent Test**: instalar o preset pela URL da tag num repositório vazio e resolver cada template.

**Acceptance Scenarios**:

1. **Given** um repositório inicializado, **When** instala o preset pela URL da versão, **Then** constituição, spec, plano, tarefas e checklist resolvidos contêm o texto central e o acréscimo da organização.

---

### User Story 5 - Ferramentas em qualquer pasta (Priority: P2)

Dentro da distro, `gh`, `jq`, `java` e as demais funcionam fora do `payin-infra`.

**Why this priority**: os repositórios de serviço usam as mesmas ferramentas (#15).

**Independent Test**: `cd ~ && jq --version && java -version`.

**Acceptance Scenarios**:

1. **Given** `task tools` executado, **When** a pessoa usa uma ferramenta em outra pasta, **Then** roda a versão fixada; um repositório com `mise.toml` próprio prevalece.

---

### Edge Cases

- Dois serviços publicam ao mesmo tempo: cada um mexe só na sua pasta do `gitops`; se o merge conflitar, o robô refaz a branch e tenta de novo, até 3 vezes.
- Pipeline repetido no mesmo commit: não cria versão nova nem MR duplicado.
- Merge sem mudança que gere versão (`docs:`, `chore:`): não publica imagem.
- Registry fora do ar: os pods em execução seguem; pods novos esperam a imagem.
- Token do robô vencido: o job de deploy falha com mensagem que aponta para `task tofu:apply`.
- Nó sem cache: o job baixa as dependências e só fica mais lento.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Um runner separado, só para a tag `integration`, MUST oferecer Docker-in-Docker; o runner comum MUST continuar sem privilégio (ADR-0006).
- **FR-002**: O template `spec-check` MUST aplicar as verificações da seção 7 do processo SDD, sem LLM.
- **FR-003**: O template de serviço Kotlin MUST ter: spec-check, lint, testes unitários e de integração, Gitleaks, Semgrep, Trivy, SBOM, imagem, versão, deploy em dev, smoke e promoção para hml (ADRs 0023, 0024, 0027).
- **FR-004**: Os jobs de Sonar e Pact MUST existir desligados por padrão e ligar por variável (F4).
- **FR-005**: A versão semântica MUST sair dos Conventional Commits; imagem, tag do Git e release MUST ter a mesma versão.
- **FR-006**: O deploy MUST referenciar a imagem por digest, e a promoção MUST usar o mesmo digest de dev.
- **FR-007**: O chart `service-base` MUST ser publicado versionado no registry do GitLab, com esquema de valores e testes no CI.
- **FR-008**: O chart MUST criar rota pública com JWT do realm `payin` validado no Gateway (ADR-0012), desligável por valor.
- **FR-009**: O Argo CD MUST criar as aplicações de serviço a partir de `services/<nome>/<ambiente>` no `gitops`.
- **FR-010**: Nós e Argo CD MUST puxar do registry local com credencial só de leitura, vinda do OpenBao.
- **FR-011**: O robô do `gitops` MUST ter acesso só a esse projeto; a credencial MUST ser mascarada e disponível só em branches protegidas.
- **FR-012**: O preset `payin-base` MUST acrescentar aos templates centrais, sem substituí-los (ADR-0034).
- **FR-013**: Projetos, runners, variáveis e tokens MUST nascer do OpenTofu; `tofu:apply` repetido MUST dar "No changes".
- **FR-014**: Com pipeline no repositório, o merge MUST exigir pipeline verde (ADR-0027).
- **FR-015**: `task tools` MUST deixar as ferramentas disponíveis em qualquer pasta da distro.
- **FR-016**: `task golden:check` MUST provar runners, registry, preset, templates e chart, com código 0 só se tudo passar.

### Key Entities

- **Template de CI**: arquivo versionado por tag, com entradas declaradas.
- **Versão de serviço**: versão semântica, SHA, digest.
- **Pasta de serviço no gitops**: valores, digest e versão do chart de um ambiente.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: O verificador reprova todos os casos negativos de US1 e aprova o positivo.
- **SC-002**: `task golden:check` passa e termina em cerca de 1 minuto com o cache quente.
- **SC-003**: Um job com Testcontainers passa no runner `integration`, e o mesmo job falha no runner comum.
- **SC-004**: O chart publicado roda um serviço *Healthy* com imagem do registry local.
- **SC-005**: Zero segredos do bloco no Git ou em logs de jobs.

## Assumptions

- F2 entregue e ambiente no ar; internet disponível para imagens e dependências.
- Uma única pessoa revisora.

## Out of Scope

- `kotlin-commons`, `hello-kotlin` e a medição do `git init` ao hml (F3.2).
- Servidores de Sonar e Pact, template Go, assinatura de imagens (F4 e F5).
