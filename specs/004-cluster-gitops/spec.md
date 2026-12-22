# Feature Specification: Cluster local com GitOps e fechamento da F1

**Feature Branch**: `004-cluster-gitops`

**Created**: 2026-12-22

**Status**: Entregue (2026-12-22)

**Etapas do roadmap**: F1.3 ([issue #19](https://github.com/diogenesjcs/payin-architecture/issues/19)), bloco da [ADR-0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md)

**Input**: User description: "Cluster kind com Argo CD, Envoy Gateway, cert-manager, External Secrets e GitLab Runner, ligado ao plano corporativo, recriável do zero; espelho do gitops no GitHub; fechamento da F1"

## Clarifications

### Session 2026-12-22

- Q: O que `task down` faz com o cluster kind? → A: Para os nós e mantém o cluster. `task up` religa. Apagar e recriar do zero é um alvo à parte (`task cluster:recreate`), usado no teste de recriação.
- Q: O GitLab Runner já vem com a tag `integration` (Docker-in-Docker privilegiado, ADR-0006)? → A: Não. Só o executor Kubernetes padrão. A tag `integration` entra na F3, com o primeiro pipeline que usar Testcontainers.
- Q: Como o GitLab espelha `payin/platform/gitops` no GitHub? → A: Push mirror por chave SSH. O GitLab gera a chave, que vira *deploy key* com escrita só no repositório `payin-gitops`. Não há token do GitHub para criar nem renovar. A criação do repositório no GitHub continua pedindo aprovação.
- Q (decidida pelo agente): Onde fica a cópia durável do conteúdo do gitops, se `task down:purge` apaga o GitLab? → A: No espelho do GitHub, que é permanente (ADR-0039, sem migração). Depois de um `down:purge`, o projeto `gitops` volta com o conteúdo importado do `payin-gitops`, sem passo manual.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Cluster no ar com HTTPS válido (Priority: P1)

A pessoa operadora roda `task up`. Sobem o plano corporativo e um cluster kind com um control-plane e
dois workers. A borda do cluster (Envoy Gateway, com certificados do cert-manager emitidos pela CA
local) responde em endereços `*.localtest.me` que não são corporativos, por HTTPS válido no navegador
do Windows, passando pelo Traefik da F1.1. De dentro do cluster, os endereços corporativos
(`gitlab`, `registry`, `sso`, `vault`) resolvem e são confiáveis.

**Why this priority**: sem cluster e sem a ligação com o plano corporativo não há GitOps, Runner nem
segredos.

**Independent Test**: com a F1.2 entregue, rodar `task up` e conferir os nós, o certificado servido
em `https://argocd.localtest.me` e um `curl` de dentro de um pod para `https://gitlab.localtest.me`.

**Acceptance Scenarios**:

1. **Given** a F1.2 no ar e nenhum cluster, **When** a pessoa roda `task up`, **Then** o comando
   termina com código 0 só quando o plano corporativo está pronto, o cluster tem três nós `Ready` e as
   aplicações de plataforma estão saudáveis.
2. **Given** o cluster no ar, **When** a pessoa acessa `https://argocd.localtest.me` no Windows ou no
   WSL, **Then** a resposta é `200` sem `-k`, com certificado emitido pela CA local via cert-manager.
3. **Given** o cluster no ar, **When** um pod faz `curl https://gitlab.localtest.me/-/health` e
   `https://sso.localtest.me/realms/corp/.well-known/openid-configuration`, **Then** ambos respondem
   sem `-k`.
4. **Given** o cluster no ar, **When** a pessoa lista as portas publicadas pelo kind, **Then** só há
   `127.0.0.1:8443` (gateway) e a porta da API do Kubernetes em `127.0.0.1`.
5. **Given** o cluster no ar, **When** a pessoa roda `task down && task up`, **Then** o mesmo cluster
   volta (sem recriação), com as aplicações saudáveis.
6. **Given** o cluster parado, **When** a pessoa roda `task up:corp`, **Then** só o plano corporativo
   sobe, como na F1.2.

---

### User Story 2 - GitOps com Argo CD e SSO (Priority: P1)

O Argo CD lê o projeto `payin/platform/gitops` do GitLab local no padrão *app of apps*. Todas as
peças de plataforma do cluster, inclusive o próprio Argo CD, são aplicações dele. A pessoa entra no
Argo CD pelo Keycloak, e o acesso segue os grupos.

**Why this priority**: é a forma de entrega de tudo o que vem depois (ADR-0007).

**Independent Test**: `argocd app list --core` mostra todas as aplicações *Synced/Healthy*; uma mudança
mesclada no `gitops` chega ao cluster sem comando manual.

**Acceptance Scenarios**:

1. **Given** o cluster no ar, **When** a pessoa lista as aplicações do Argo CD, **Then** todas estão
   *Synced* e *Healthy*: Argo CD, Envoy Gateway, cert-manager, External Secrets, GitLab Runner e os
   namespaces de ambiente.
2. **Given** o Argo CD no ar, **When** um merge na `main` do `gitops` muda um recurso, **Then** o
   cluster reflete a mudança em até 5 minutos, sem comando manual.
3. **Given** um recurso gerido alterado à mão no cluster, **When** o Argo CD reconcilia, **Then** o
   recurso volta ao que está no Git.
4. **Given** o navegador do Windows, **When** `teste-admin` entra no Argo CD pelo Keycloak, **Then**
   ele tem papel de administrador; **When** `teste-dev` entra, **Then** ele só lê.
5. **Given** o Argo CD no ar, **When** a pessoa tenta o login local do `admin`, **Then** ele está
   desligado depois do bootstrap.

---

### User Story 3 - Segredos do cofre e ambientes isolados (Priority: P2)

Os namespaces `payin-dev` e `payin-hml` existem com cotas e NetworkPolicies *default deny*. O External
Secrets autentica no OpenBao pelo método Kubernetes e materializa segredos de `kv/` no cluster.

**Why this priority**: os serviços da F4 dependem disso, mas nada da F1 quebra sem.

**Independent Test**: um `ExternalSecret` de exemplo em `payin-dev` fica `SecretSynced`; um pod em
`payin-dev` não alcança um pod em `payin-hml`.

**Acceptance Scenarios**:

1. **Given** um valor em `kv/dev/exemplo`, **When** o `ExternalSecret` de exemplo de `payin-dev`
   reconcilia, **Then** ele fica `SecretSynced` e o `Secret` tem o valor do cofre.
2. **Given** o valor alterado no cofre, **When** passa o intervalo de atualização, **Then** o `Secret`
   no cluster muda, sem commit.
3. **Given** um `ExternalSecret` em `payin-dev` apontando para `kv/platform/...`, **When** reconcilia,
   **Then** falha por permissão (a identidade do cluster para `payin-dev` só lê `kv/dev`).
4. **Given** os namespaces de ambiente, **When** um pod de `payin-dev` tenta falar com um pod de
   `payin-hml`, **Then** a conexão é recusada; DNS e saída explicitamente liberadas funcionam.
5. **Given** os namespaces de ambiente, **When** a pessoa consulta as cotas, **Then** cada um tem
   `ResourceQuota` e `LimitRange`.

---

### User Story 4 - Pipelines rodam no cluster (Priority: P2)

O GitLab Runner roda no cluster com executor Kubernetes, registrado por OpenTofu. Um job de um projeto
do GitLab vira um pod e termina com sucesso.

**Why this priority**: a F3 constrói o golden path sobre ele.

**Independent Test**: um pipeline de teste no projeto `ci-templates` passa, e o job aparece como pod
no namespace do Runner.

**Acceptance Scenarios**:

1. **Given** o cluster e o GitLab no ar, **When** a pessoa consulta os runners da instância no GitLab,
   **Then** há um runner *online* com executor Kubernetes.
2. **Given** o runner online, **When** um pipeline de teste roda, **Then** o job passa, roda como pod
   com `requests/limits` e o pod some ao final.
3. **Given** o token de registro, **When** a pessoa procura por ele, **Then** ele está só no OpenBao e
   no cluster (`Secret` via External Secrets), não no Git nem em saídas.

---

### User Story 5 - Espelho do gitops no GitHub (Priority: P2)

Cada push na `main` do `payin/platform/gitops` aparece no repositório público `payin-gitops` do
GitHub.

**Why this priority**: torna o GitOps visível no portfólio e serve de cópia durável do conteúdo.

**Independent Test**: mesclar uma mudança no `gitops` e ver o mesmo commit no GitHub.

**Acceptance Scenarios**:

1. **Given** o espelho configurado, **When** um merge entra na `main` do `gitops`, **Then** o mesmo
   commit aparece no `payin-gitops` em até 5 minutos.
2. **Given** a *deploy key* do espelho, **When** a pessoa a consulta no GitHub, **Then** ela tem
   escrita só no `payin-gitops`.
3. **Given** um `down:purge` seguido de `up:corp` e `tofu:apply`, **When** o projeto `gitops` é
   recriado, **Then** ele volta com o conteúdo do `payin-gitops` e o espelho funcionando.

---

### User Story 6 - Recriação do zero e fechamento da F1 (Priority: P3)

A pessoa recria o cluster do zero com um comando e mede o tempo e a memória. O roadmap registra os
valores e a F1 é fechada.

**Why this priority**: prova a promessa de cluster descartável (ADR-0004) e fecha a fase.

**Independent Test**: `time task cluster:recreate` termina em menos de 15 minutos com todas as
aplicações *Synced/Healthy*.

**Acceptance Scenarios**:

1. **Given** o cluster no ar, **When** a pessoa roda `task cluster:recreate`, **Then** o cluster é
   apagado e recriado, e o comando termina em menos de 15 minutos com todas as aplicações
   *Synced/Healthy*.
2. **Given** a recriação, **When** ela termina, **Then** o plano corporativo não foi afetado (GitLab,
   Keycloak e OpenBao continuaram respondendo).
3. **Given** a aprovação da pessoa, **When** ela roda `task down:purge`, `task up`, `task vault:init` e
   `task tofu:apply`, **Then** tudo volta do zero e o tempo total e a memória ficam registrados.
4. **Given** as medições, **When** a F1 fecha, **Then** o roadmap tem os valores e o critério de
   pronto da F1 marcado.

---

### Edge Cases

- Porta 8443 ocupada: `task up` falha no pré-voo antes de criar o cluster, dizendo quem ocupa.
- Cluster parado há dias: `task up` religa; se um nó não voltar, o comando diz para usar
  `task cluster:recreate`.
- OpenBao fechado ou não inicializado: `task up` não cria o cluster e diz o que fazer.
- `tofu:apply` da F1.2 nunca rodado: o bootstrap do cluster falha dizendo para rodá-lo antes.
- GitLab ainda não pronto quando o Argo CD sobe: o Argo CD tenta de novo sozinho; `task up` espera as
  aplicações até um limite e então falha mostrando quais estão fora.
- Repositório `payin-gitops` ainda inexistente no GitHub: o espelho não é criado e o `tofu:apply`
  avisa (sem falhar o resto).
- Sem acesso ao GitHub (offline): o cluster sobe normalmente; só o espelho fica atrasado.
- CA local recriada (`ca:init` de novo): o `ClusterIssuer` e a confiança do cluster precisam ser
  refeitos; `task cluster:recreate` resolve.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `task up` MUST subir o plano corporativo e, em seguida, o cluster; criar o cluster se
  não existir e religá-lo se estiver parado.
- **FR-002**: O cluster MUST ter 1 control-plane e 2 workers, com a imagem do nó fixada por digest.
- **FR-003**: A porta 443 do nó de gateway MUST ser publicada só em `127.0.0.1:8443`; a API do
  Kubernetes só em `127.0.0.1` (ADR-0037).
- **FR-004**: Os nós MUST confiar na CA local, e os pods MUST resolver os endereços corporativos para
  a borda do plano corporativo (ADR-0010).
- **FR-005**: cert-manager MUST emitir certificados por um `ClusterIssuer` da CA local; Envoy Gateway
  MUST ter um `Gateway` compartilhado que termina TLS para os hosts do cluster.
- **FR-006**: Argo CD MUST ler `payin/platform/gitops` do GitLab local, no padrão *app of apps*, e
  gerir todas as peças de plataforma do cluster, inclusive ele mesmo.
- **FR-007**: Argo CD MUST usar o client `argocd` do Keycloak; `platform-admins` → administrador,
  `payin-oncall` e `payin-devs` → leitura; login local do `admin` desligado depois do bootstrap.
- **FR-008**: External Secrets MUST autenticar no OpenBao pelo método Kubernetes, com papéis por
  namespace que só leem o caminho do próprio ambiente.
- **FR-009**: Os namespaces `payin-dev` e `payin-hml` MUST ter `ResourceQuota`, `LimitRange` e
  NetworkPolicy *default deny* com liberação explícita de DNS.
- **FR-010**: O GitLab Runner MUST ser registrado por OpenTofu como runner da instância, com executor
  Kubernetes; o token MUST ir para o OpenBao e chegar ao cluster pelo External Secrets.
- **FR-011**: O projeto `gitops` MUST ter push mirror por chave SSH para `payin-gitops`; a chave
  pública MUST ser registrada como *deploy key* com escrita só nesse repositório.
- **FR-012**: Depois de um `down:purge`, o projeto `gitops` MUST voltar com o conteúdo do
  `payin-gitops` sem passo manual.
- **FR-013**: `task down` MUST parar o cluster sem apagá-lo; `task cluster:recreate` MUST apagar e
  recriar; `task down:purge` MUST também apagar o cluster, com a mesma confirmação.
- **FR-014**: Nenhum segredo MUST ir para o Git (nem no `payin-infra` nem no `gitops`); credenciais do
  bootstrap vêm de `~/.payin/secrets/` ou do OpenBao.
- **FR-015**: As versões de kind (imagem do nó com digest), Argo CD, Envoy Gateway, cert-manager,
  External Secrets e GitLab Runner MUST estar fixadas no plano e no código, sem `latest`.
- **FR-016**: O README MUST descrever a ordem dos comandos, os endereços do cluster, o login no
  Argo CD e a recriação.

### Key Entities

- **Cluster**: nome, nós, imagem do nó, portas publicadas, estado (inexistente, parado, no ar).
- **Aplicação do Argo CD**: nome, origem no `gitops`, namespace, estado de sincronização e saúde.
- **Ambiente**: namespace, cota, limites, políticas de rede, papel no OpenBao.
- **Espelho**: projeto de origem, repositório de destino, chave, último push.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `task cluster:recreate` termina em menos de 15 minutos com todas as aplicações
  *Synced/Healthy* (critério de saída da issue).
- **SC-002**: `task down && task up` com o cluster existente fica pronto em menos de 5 minutos.
- **SC-003**: Um push na `main` do `gitops` aparece no GitHub em até 5 minutos.
- **SC-004**: `https://argocd.localtest.me` responde `200` sem `-k` no Windows e no WSL.
- **SC-005**: A memória em repouso dos dois planos é medida e registrada no roadmap.
- **SC-006**: Nenhum segredo, chave ou estado do OpenTofu aparece no Git, em `docker inspect` ou nas
  saídas dos comandos.
- **SC-007**: O critério de pronto da F1 no roadmap está cumprido, com os valores medidos.

## Assumptions

- A F1.2 está entregue: GitLab, Keycloak (client `argocd`), OpenBao (auth Kubernetes habilitado,
  `kv/`) e o projeto `gitops` existem.
- O Docker do WSL tem memória para os dois planos (24 GiB na distro; o plano corporativo usa ~3,6 GiB).
- O `gh` autenticado tem permissão para criar o `payin-gitops` e registrar a *deploy key*, sempre com
  aprovação da pessoa antes.
- Os charts de terceiros vêm dos repositórios públicos oficiais.

## Out of Scope

- Bancos, Kafka e telemetria (F2).
- Tag `integration` do Runner com DinD privilegiado (F3).
- Chart base `service-base` e pipelines de serviço (F3).
- Políticas de borda (JWT, rate limit) no Envoy Gateway (F4, com a primeira API).
