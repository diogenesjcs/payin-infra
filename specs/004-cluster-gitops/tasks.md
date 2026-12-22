---
description: "Tarefas da feature 004-cluster-gitops"
---

# Tasks: Cluster local com GitOps e fechamento da F1

**Input**: Design documents from `/specs/004-cluster-gitops/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/cli.md](contracts/cli.md), [quickstart.md](quickstart.md)

**Tests**: os testes de cada história são os cenários do [quickstart](quickstart.md), rodados como
comandos. Cada história termina com a execução deles.

**Organization**: uma fase por história. Uma tarefa = um commit (constituição, fluxo).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: pode rodar em paralelo (arquivos diferentes, sem dependência)
- **[Story]**: história da spec (US1 a US6)

---

## Phase 1: Setup

**Purpose**: nomes, portas e a configuração do kind

- [ ] T001 Acrescentar a `scripts/lib/paths.sh` `CLUSTER_NAME=payin`, `KUBE_CONTEXT=kind-payin`, as portas 8443 e 6443 e `CLUSTER_WAIT_TIMEOUT` (padrão 900); criar `cluster/kind.yaml` com os três nós, a imagem com digest, `apiServerAddress`/porta, `extraPortMappings` 30443 → `127.0.0.1:8443` no worker de borda e a montagem da CA (research R1, R2; data-model `Cluster`)
- [ ] T002 [P] Criar `cluster/coredns.yaml` com o Corefile padrão do kind 0.33 e a reescrita dos hosts corporativos para `payin-edge` (research R3)

---

## Phase 2: Foundational

**Purpose**: segredos novos no cofre, antes de qualquer cluster

- [ ] T003 Em `tofu/openbao`: `kv/platform/ca` a partir de `~/.payin/ca/` e as políticas `eso-platform`, `eso-dev`, `eso-hml` (research R6, R7; data-model `Caminhos novos`)
- [ ] T004 Em `tofu/gitlab`: deploy token `read_repository` no `gitops` → `kv/platform/argocd/repo`; `gitlab_user_runner` da instância → `kv/platform/gitlab-runner/token` (research R5, R8)

**Checkpoint**: `task tofu:apply` com "No changes" na segunda execução; os três caminhos existem no cofre.

---

## Phase 3: User Story 1 - Cluster no ar com HTTPS válido (Priority: P1) 🎯 MVP

**Goal**: cluster de 3 nós, ligado ao plano corporativo, com borda HTTPS e segredos de plataforma.

**Independent Test**: quickstart US1.

- [ ] T005 [US1] Criar `scripts/cluster.sh up|stop`: pré-voo (porta 8443, OpenBao aberto, caminhos da F1.2 no cofre), criação ou religação, CA nos nós, Traefik e OpenBao na rede `kind` (alias `payin-edge`), CoreDNS (FR-001 a FR-004; research R2, R3, R4; contrato)
- [ ] T006 [US1] Criar `tofu/cluster/` (`versions.tf`, `encryption.tf`, `main.tf`): config do auth Kubernetes com a CA e o host do cluster atual, papéis `eso-platform`, `eso-dev`, `eso-hml`; `cluster.sh up` aplica o módulo depois da criação (research R6)
- [ ] T007 [US1] Criar `cluster/gitops/` com `bootstrap/root.yaml` e as aplicações `cert-manager`, `envoy-gateway`, `external-secrets` e `platform` (ClusterIssuer, Gateway com certificado curinga, `ClusterSecretStore` `openbao-platform`, `ExternalSecret` da CA, ConfigMap da CA), com versões fixadas e ondas (research R1, R4, R7; data-model `Aplicação do Argo CD`)
- [ ] T008 [US1] Em `cluster.sh up`: instalar o Argo CD com `cluster/argocd-bootstrap.yaml`, criar o `Secret` de repositório a partir de `kv/platform/argocd/repo`, aplicar o `root` e esperar as aplicações; empurrar `cluster/gitops/` para o projeto `gitops` do GitLab por MR (research R4, R5)
- [ ] T009 [US1] Em `Taskfile.yml`: `up` e `down` compostos, `cluster:up`, `cluster:stop` (contrato)
- [ ] T010 [US1] Rodar os cenários US1 do quickstart e registrar os resultados

---

## Phase 4: User Story 2 - GitOps com Argo CD e SSO (Priority: P1)

**Goal**: o Argo CD gere a si mesmo, com SSO e RBAC por grupo.

**Independent Test**: quickstart US2.

- [ ] T011 [US2] Aplicação `argocd` no `gitops`: mesmos valores do bootstrap + `oidc.config` (client `argocd`, `rootCA`, escopo `groups`), RBAC, `admin.enabled: false`, `HTTPRoute` `argocd.localtest.me`, `ExternalSecret`s do client secret e do repositório (FR-006, FR-007; research R5)
- [ ] T012 [US2] Rodar os cenários US2 por comando; pedir à pessoa o login no navegador (US2-4) e registrar

---

## Phase 5: User Story 3 - Segredos do cofre e ambientes isolados (Priority: P2)

**Goal**: `payin-dev` e `payin-hml` com cotas, políticas de rede e leitura do cofre por ambiente.

**Independent Test**: quickstart US3.

- [ ] T013 [US3] Aplicação `environments` no `gitops`: namespaces, `ResourceQuota`, `LimitRange`, NetworkPolicies, `ClusterSecretStore`s `openbao-dev` e `openbao-hml` com `namespaceSelector`, `ExternalSecret` de exemplo em `payin-dev` (FR-008, FR-009; research R6, R10; data-model `Ambiente`)
- [ ] T014 [US3] Rodar os cenários US3 e registrar

---

## Phase 6: User Story 4 - Pipelines rodam no cluster (Priority: P2)

**Goal**: Runner online com executor Kubernetes; job vira pod.

**Independent Test**: quickstart US4.

- [ ] T015 [US4] Aplicação `gitlab-runner` no `gitops`: chart 0.96.0, `ExternalSecret` do token, CA local, `requests/limits` por job (FR-010; research R8)
- [ ] T016 [US4] Pipeline de prova no projeto `ci-templates` (MR no GitLab); rodar os cenários US4 e registrar

---

## Phase 7: User Story 5 - Espelho do gitops no GitHub (Priority: P2)

**Goal**: push na `main` do `gitops` aparece no `payin-gitops`; o `gitops` volta do GitHub depois de um purge.

**Independent Test**: quickstart US5.

- [ ] T017 [US5] **Com aprovação da pessoa**: criar o repositório público `payin-gitops` no GitHub e empurrar o conteúdo atual do projeto `gitops`
- [ ] T018 [US5] Em `tofu/gitlab`: `gitlab_project_push_mirror` por chave SSH com `host_keys` do GitHub; `import_url` do `gitops` quando o `payin-gitops` existe (`tofu.sh` confere e passa a variável); criar `scripts/github-mirror.sh` e o alvo `github:mirror` (FR-011, FR-012; research R9; contrato)
- [ ] T019 [US5] Recriar o projeto `gitops` do GitLab por import (o atual tem só o conteúdo deste bloco, já no GitHub); tirar `cluster/gitops/` do `payin-infra` com nota no README; rodar os cenários US5 e registrar

---

## Phase 8: User Story 6 - Recriação do zero e fechamento da F1 (Priority: P3)

**Goal**: recriação medida e F1 fechada.

**Independent Test**: quickstart US6.

- [ ] T020 [US6] `cluster.sh recreate` com confirmação e alvo `cluster:recreate`; `corp.sh purge` também apaga o cluster e move o estado de `tofu/cluster`; `tofu.sh` aplica `cluster` só se o cluster existir (FR-013; contrato)
- [ ] T021 [US6] Rodar US6-1 e US6-2; **com aprovação da pessoa**, US6-3 (`down:purge` e subida do zero); medir tempo e memória (SC-001, SC-005)

---

## Phase 9: Polish & Cross-Cutting Concerns

- [ ] T022 [P] README: ordem dos comandos, endereços do cluster, login no Argo CD, recriação, onde está o `gitops`, solução de problemas (FR-016)
- [ ] T023 [P] No `payin-architecture`: convenções §1 (endereços do cluster) e §5 (caminhos novos no cofre); nota na issue #19 sobre *deploy key* em vez de token
- [ ] T024 Conferir SC-006 (`git ls-files`, `gitops`, `docker inspect`, saídas)
- [ ] T025 Fechamento da F1 no roadmap do `payin-architecture` com os valores medidos (SC-007); marcar a 004 como entregue em `specs/README.md` e o `Status` da spec

---

## Dependencies & Execution Order

| Fase | Depende de |
|---|---|
| Setup (T001–T002) | 003 entregue |
| Foundational (T003–T004) | — |
| US1 (T005–T010) | T001–T004 |
| US2 (T011–T012) | US1 |
| US3 (T013–T014) | US1 |
| US4 (T015–T016) | US1 |
| US5 (T017–T019) | US1 e aprovação de criar o repositório |
| US6 (T020–T021) | US1–US5 e aprovação de apagar volumes |
| Polish (T022–T025) | US1–US6 |

Dentro de US1: T005 → T006 → T007 → T008 → T009. US2, US3 e US4 podem seguir em qualquer ordem.

## Parallel Example

```text
Setup:  T002 junto com T001.
Depois de US1: T013 (ambientes) e T015 (Runner) em MRs separados no gitops.
Polish: T022 e T023 juntos.
```

## Implementation Strategy

1. **MVP = US1**: cluster com borda, CA e segredos de plataforma; destrava tudo o mais.
2. **US2**: Argo CD completo, com SSO.
3. **US3 e US4**: ambientes e Runner, base da F3 e da F4.
4. **US5**: espelho; só depois da aprovação de criar o repositório.
5. **US6**: recriação e fechamento da fase; o `down:purge` só com aprovação.
6. Cada tarefa vira um commit em Conventional Commits; mudanças no `gitops` entram por MR no GitLab
   (depois do T017, o espelho as leva ao GitHub).
