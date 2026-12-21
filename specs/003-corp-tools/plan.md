# Implementation Plan: Ferramentas corporativas configuradas por código

**Branch**: `003-corp-tools` | **Date**: 2026-12-21 | **Spec**: [spec.md](./spec.md)

**Etapa**: F1.2 ([issue #18](https://github.com/diogenesjcs/payin-architecture/issues/18))

## Summary

O `compose.yaml` ganha GitLab, Keycloak (com PostgreSQL) e OpenBao atrás da borda da 002. Os
segredos chegam aos contêineres como segredos do compose com origem `environment`, copiados com
dono e modo certos e fora do `docker inspect` (medido, [R1](research.md#r1-como-os-contêineres-leem-os-segredos-de-payinsecrets)).

O `corp.sh` ganha:

- o pré-voo da porta 2222;
- a exportação dos segredos para o compose;
- a abertura automática do OpenBao;
- o `purge` com confirmação.

Três scripts novos: `vault.sh` (inicialização única), `gitlab-token.sh` (token de administração) e
`tofu.sh`. O `tofu.sh` aplica `tofu/keycloak`, `tofu/openbao` e `tofu/gitlab` em ordem, com estado
criptografado em `~/.payin/tofu/`.

O SSO do GitLab é configurado no arranque com um segredo de client gerado antes. Os administradores
são pré-criados pelo OpenTofu e ligados pelo e-mail, porque administrador por grupo é recurso pago
([R5](research.md#r5-login-oidc-no-gitlab-ce-e-administradores)).

## Technical Context

**Language/Version**: Bash 5, Taskfile v3, Compose Specification, HCL (OpenTofu 1.13.12), Ruby
(trecho do `GITLAB_OMNIBUS_CONFIG`)

**Primary Dependencies**: imagens e providers fixados na F1.0:

- GitLab CE 19.7.0, Keycloak 26.8.4, PostgreSQL 18.7, OpenBao 2.7.4;
- providers keycloak 5.11.0, gitlab 19.7.0, vault 5.14.0;
- CLI `bao` 2.7.4 e `jq` do `mise.toml`.

Nenhum componente novo.

**Storage**: volumes `gitlab-config`, `gitlab-logs`, `gitlab-data`, `keycloak-db-data`,
`openbao-data`; estado em `~/.payin/tofu/<módulo>/terraform.tfstate` (criptografado)

**Testing**: cenários como comandos no [quickstart.md](quickstart.md); login no navegador pela pessoa

**Target Platform**: distro `Ubuntu-24.04` no WSL2, Docker Desktop 28.5, Windows 11 (Edge ou Chrome)

**Project Type**: repositório de infraestrutura

**Performance Goals**: `task up:corp` < 5 min com volumes, < 15 min na primeira vez (SC-004)

**Constraints**: nenhum segredo no Git, no `docker inspect` ou na saída; portas só em loopback; tudo
idempotente; `down:purge` só com confirmação

**Scale/Scope**: 4 serviços novos, 8 segredos gerados novos, 3 segredos produzidos, 3 módulos
OpenTofu, 3 usuários de teste, 5 clients OIDC, 6 grupos e 4 projetos no GitLab

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0003](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0003-ambiente-local-com-fidelidade-corporativa.md) | Plano corporativo em compose, orçamento de ~24 GB do WSL |
| [0005](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0005-scm-e-ci-com-gitlab.md) | GitLab CE com tuning de memória, registry e packages |
| [0011](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0011-identidade-com-keycloak.md) | Realms `corp` e `payin`, grupos, clients e scopes por OpenTofu |
| [0013](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0013-segredos-com-openbao-e-external-secrets.md) | OpenBao, KV v2, transit, OIDC, auth Kubernetes declarado |
| [0027](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0027-ambientes-branching-e-promocao.md) | `main` protegida, squash; aprovação não obrigatória no CE (nota datada, FR-021) |
| [0028](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0028-iac-com-opentofu-e-taskfile.md) | Configuração em OpenTofu; Taskfile fino |
| [0029](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0029-organizacao-de-repositorios.md) | Grupos e projetos da plataforma |
| [0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md) | Nada de versão nova; tudo já fixado |
| [0037](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0037-borda-do-host.md) | Rotas novas na borda, TLS terminado no Traefik |
| [0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md) | Bloco = feature; estado local em `~/.payin/tofu/`; mirrors depois |
| [Convenções §1 e §5](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md) | Endereços, porta 2222, segredos e caminhos (atualizadas, FR-021) |

## Consumo de recursos

| Componente | Esperado em repouso | Limite no compose |
|---|---|---|
| GitLab | 2,5 a 3,5 GB | 4 GB |
| Keycloak | 500 a 700 MB | 1 GB |
| PostgreSQL do Keycloak | 30 a 60 MB | 256 MB |
| OpenBao | 50 a 100 MB | 256 MB |
| Borda + Mailpit | ~30 MB (medido na 002) | 192 MB |
| **Total** | **< 5 GB (SC-005)** | **5,7 GB** |
| Disco | ~4 GB de imagens; volume do GitLab cresce com repositórios e imagens | — |

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Princípio | Verificação | Resultado |
|---|---|---|
| I. Tudo como código | Compose, `openbao/config.hcl`, rotas, três módulos OpenTofu, `config/corp-users.yaml`, scripts | ✔ |
| II. Recriável sem passos manuais | `up:corp` abre o cofre; `tofu:apply` gera o token; `vault:init` roda uma vez na vida do volume; a única entrada é o login de teste no navegador | ✔ |
| III. Nenhum segredo no Git | Valores só em `~/.payin/`; nada no `docker inspect` (R1); estado criptografado fora do repositório | ✔ |
| IV. Versões fixadas no código | Tudo da F1.0; nenhum componente novo | ✔ |
| V. Decisões vêm das ADRs | Ferramentas e estrutura pelas ADRs; os limites do CE ficam registrados na ADR-0027 e na spec | ✔ |
| VI. Verificável por comando | Cada cenário tem comando no quickstart, menos o login no navegador, que é a entrada da pessoa | ✔ |
| VII. Orçamento de recursos | Limites declarados; medição no fechamento (SC-005) | ✔ |

Reavaliação após a fase 1: sem mudanças. **Gate aprovado**, com as exceções abaixo.

## Complexity Tracking

| Exceção | Por que é necessária | Alternativa mais simples rejeitada |
|---|---|---|
| Chave de abertura do OpenBao no disco, com uma parte só | Requisito da issue: abertura automática sem passos manuais; o lab não tem KMS | Abrir à mão a cada subida: viola o princípio II e o critério de saída |
| Administradores do GitLab pré-criados pelo OpenTofu, em vez de vir do grupo do OIDC | `admin_groups` é Premium | Promover o usuário depois do primeiro login: exige um segundo passo manual |
| `entrypoint` do Keycloak em `bash -c` para ler segredos | O Keycloak não lê `*_FILE`, e variável no contêiner aparece no `docker inspect` | Variáveis de ambiente diretas: violam FR-008 |

## Project Structure

### Documentation (this feature)

```text
specs/003-corp-tools/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── cli.md
├── checklists/
│   ├── requirements.md
│   └── operations.md
└── tasks.md
```

### Source Code (repository root)

```text
compose.yaml                 # + gitlab, keycloak, keycloak-db, openbao; segredos environment; volumes
config/
├── secrets.list             # + 8 segredos gerados (R2)
└── corp-users.yaml          # usuários de teste: nome, e-mail, grupos (fonte única)
edge/
├── traefik.yml              # + readTimeout do websecure (R13)
└── dynamic/routes.yml       # + rotas gitlab, registry, sso, vault
openbao/
└── config.hcl               # raft, listener sem TLS, api_addr (R7)
tofu/
├── keycloak/                # versions.tf (F1.0) + main.tf, variables.tf, encryption.tf
├── openbao/                 # idem
└── gitlab/                  # idem
scripts/
├── corp.sh                  # + segredos para o compose, porta 2222, abertura do cofre, purge
├── vault.sh                 # task vault:init
├── gitlab-token.sh          # task gitlab:token
├── tofu.sh                  # task tofu:plan | tofu:apply
└── lib/
    ├── paths.sh             # + TOFU_DIR, PURGED_DIR, nomes dos segredos produzidos
    └── compose-env.sh       # exporta PAYIN_SECRET_<NOME> a partir de ~/.payin/secrets
Taskfile.yml                 # + vault:init, gitlab:token, tofu:plan, tofu:apply, down:purge
README.md                    # ordem dos comandos, abertura automática local, login de teste
```

Fora deste repositório (FR-021): nota datada na ADR-0027 e convenções §5 no `payin-architecture`.

**Structure Decision**: mesmo padrão da 001 e da 002: lógica em `scripts/`, alvos finos. Um diretório
por módulo OpenTofu, sem módulos compartilhados: são três providers diferentes e nenhum lê o estado
do outro ([R8](research.md#r8-opentofu-estado-local-criptografado)). O bloco `encryption` se repete
nos três, porque o OpenTofu não herda configuração entre raízes.
