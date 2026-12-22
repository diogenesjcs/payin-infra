# Implementation Plan: Cluster local com GitOps e fechamento da F1

**Branch**: `004-cluster-gitops` | **Date**: 2026-12-22 | **Spec**: [spec.md](./spec.md)

**Etapa**: F1.3 ([issue #19](https://github.com/diogenesjcs/payin-architecture/issues/19))

## Summary

Um script novo, `cluster.sh`, cria ou religa o cluster kind `payin`: 1 control-plane e 2 workers, com
a borda em `127.0.0.1:8443`, que o Traefik da F1.1 já repassa por SNI.

O script também liga os dois planos:

- o Traefik e o OpenBao entram na rede `kind`;
- o CoreDNS reescreve os hosts corporativos para o Traefik;
- os nós confiam na CA local.

Depois disso, o script instala o Argo CD por Helm e entrega o resto ao GitOps. Um módulo OpenTofu
novo, `tofu/cluster`, liga o auth Kubernetes do OpenBao ao cluster recém-criado
([R6](research.md#r6-auth-kubernetes-do-openbao-e-external-secrets)).

O repositório `payin/platform/gitops` passa a ter o *app of apps*. As aplicações são Argo CD, Envoy
Gateway, cert-manager, External Secrets, GitLab Runner, as configurações de plataforma e os ambientes
`payin-dev` e `payin-hml`. Os segredos chegam pelo External Secrets a partir do OpenBao; nada vai
para o Git.

O módulo `gitlab` ganha mais quatro peças:

- o token de leitura do Argo CD;
- o registro do Runner;
- o push mirror por chave SSH para o `payin-gitops`;
- a restauração do `gitops` por importação do GitHub ([R9](research.md#r9-espelho-e-restauração-do-gitops)).

## Technical Context

**Language/Version**: Bash 5, Taskfile v3, HCL (OpenTofu 1.13.12), YAML (kind, Helm values,
manifestos Kubernetes, Argo CD)

**Primary Dependencies**: kind 0.33.0 com `kindest/node:v1.37.0@sha256:a1ed56cf…`, kubectl 1.38.0,
helm 4.3.3 (todos do `mise.toml`); charts Argo CD 10.20.12, Envoy Gateway 1.10.1, cert-manager
v1.21.4, External Secrets 2.15.0, GitLab Runner 0.96.0 ([R1](research.md#r1-versões)); providers da
F1.2 (gitlab 19.7.0, vault 5.14.0). Nenhum provider novo: o cluster é configurado pelo Argo CD, não
pelo OpenTofu.

**Storage**: estado do kind nos contêineres dos nós; estado do OpenTofu em
`~/.payin/tofu/cluster/` (criptografado); conteúdo do `gitops` no GitLab, com cópia no GitHub

**Testing**: cenários como comandos no [quickstart.md](quickstart.md); login no Argo CD pelo navegador
da pessoa

**Target Platform**: distro `Ubuntu-24.04` no WSL2, Docker Desktop, Windows 11

**Project Type**: repositório de infraestrutura + repositório GitOps

**Performance Goals**: `task cluster:recreate` < 15 min (SC-001); `task down && task up` < 5 min
(SC-002)

**Constraints**: nenhum segredo no Git (nem no `gitops`, que é público); portas só em loopback;
idempotente; recriação do cluster não toca o plano corporativo

**Scale/Scope**: 1 cluster de 3 nós, 7 aplicações do Argo CD, 2 ambientes, 1 módulo OpenTofu novo,
1 repositório novo no GitHub

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0004](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0004-kubernetes-local-com-kind.md) | kind 1 CP + 2 workers, versão fixada; porta da borda pela ADR-0037 |
| [0006](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0006-gitlab-runner-executor-kubernetes.md) | Runner com executor Kubernetes; tag `integration` com DinD fica para a F3 (clarificação) |
| [0007](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0007-cd-gitops-com-argo-cd.md) | Argo CD, *app of apps*, lendo `platform/gitops`; SSO pelo Keycloak |
| [0008](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0008-empacotamento-com-helm.md) | Charts oficiais com `values` no `gitops` |
| [0009](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0009-borda-gateway-api-envoy-gateway.md) | Envoy Gateway, `Gateway` compartilhado, `HTTPRoute` |
| [0010](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0010-tls-e-dns-locais.md) | `ClusterIssuer` da CA local; reescrita de DNS no CoreDNS |
| [0013](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0013-segredos-com-openbao-e-external-secrets.md) | External Secrets com auth Kubernetes no OpenBao |
| [0027](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0027-ambientes-branching-e-promocao.md) | Namespaces `payin-dev` e `payin-hml`; mudanças no `gitops` por MR |
| [0028](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0028-iac-com-opentofu-e-taskfile.md) | Configuração por OpenTofu; Taskfile fino |
| [0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md) | Versões fixadas no plano; majors com menos de 30 dias ficam de fora |
| [0037](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0037-borda-do-host.md) | Gateway do kind em `127.0.0.1:8443`, atrás do passthrough do Traefik |
| [0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md) | Bloco = feature; mirror no GitHub; fechamento da F1 |

## Consumo de recursos

| Componente | Esperado em repouso |
|---|---|
| Nós do kind (kubelet, etcd, API, CoreDNS, kindnet) | ~1,5 GiB |
| Argo CD | ~500 MiB |
| Envoy Gateway + Envoy | ~200 MiB |
| cert-manager | ~100 MiB |
| External Secrets | ~100 MiB |
| GitLab Runner (ocioso) | ~60 MiB |
| **Cluster** | **~2,5 GiB** |
| **Dois planos** | **~6 GiB** (o plano corporativo mediu 3,6 GiB) |

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Princípio | Verificação | Resultado |
|---|---|---|
| I. Tudo como código | Config do kind, `cluster.sh`, módulo `tofu/cluster`, repositório `gitops` com todas as aplicações | ✔ |
| II. Recriável sem passos manuais | `task cluster:recreate` faz tudo; o `gitops` volta do GitHub depois de um purge; a única entrada é o login no navegador e as aprovações de criar o repositório e apagar volumes | ✔ |
| III. Nenhum segredo no Git | Segredos só no OpenBao e em `Secret`s criados pelo External Secrets; o `gitops` público só tem referências | ✔ |
| IV. Versões fixadas no código | Charts e imagem do nó por versão e digest; nada de `latest` | ✔ |
| V. Decisões vêm das ADRs | Todas as peças estão em ADRs aceitas; as escolhas deste bloco estão nas clarificações | ✔ |
| VI. Verificável por comando | Cada cenário tem comando no quickstart, menos o login no navegador | ✔ |
| VII. Orçamento de recursos | Estimativa acima; medição no fechamento (SC-005) | ✔ |

Reavaliação após a fase 1: sem mudanças. **Gate aprovado**, com as exceções abaixo.

## Complexity Tracking

| Exceção | Por que é necessária | Alternativa mais simples rejeitada |
|---|---|---|
| Chave da CA local no OpenBao e num `Secret` do cluster | O `ClusterIssuer` do tipo CA precisa da chave para emitir | Emitir à mão com `mkcert` e copiar: sem renovação, viola a ADR-0010 |
| Módulo OpenTofu `cluster` separado, aplicado a cada recriação | A CA e o endereço da API do cluster mudam a cada `kind create`, e o plano corporativo não pode depender do cluster | Colocar no módulo `openbao`: o `tofu:apply` passaria a exigir o cluster no ar |
| `Secret` de repositório do Argo CD criado pelo script antes do External Secrets assumir | O Argo CD precisa ler o `gitops` para instalar o próprio External Secrets | Tornar o `gitops` público no GitLab: obrigaria abrir a visibilidade dos grupos da F1.2 |
| ConfigMap do CoreDNS aplicado pelo script, fora do Argo CD | É do kubeadm e precisa existir antes do Argo CD falar com o GitLab | Gerir pelo Argo CD: o Argo CD não alcança o GitLab sem ele |

## Project Structure

### Documentation (this feature)

```text
specs/004-cluster-gitops/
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
cluster/
├── kind.yaml                # nós, imagem com digest, portas, montagem da CA (R2)
├── coredns.yaml             # Corefile com a reescrita dos hosts corporativos (R3)
├── argocd-bootstrap.yaml    # valores mínimos do Argo CD no bootstrap (R4)
└── gitops/                  # conteúdo inicial do repositório gitops, empurrado ao payin-gitops (R9)
    ├── bootstrap/root.yaml
    ├── apps/                # argocd, envoy-gateway, cert-manager, external-secrets, gitlab-runner, platform, environments
    ├── values/
    ├── platform/            # ClusterIssuer, Gateway, ClusterSecretStores, HTTPRoutes, ExternalSecrets
    └── environments/        # payin-dev, payin-hml
tofu/
├── gitlab/                  # + deploy token, runner, push mirror, import do gitops (R5, R8, R9)
├── openbao/                 # + kv/platform/ca, políticas e papéis dos ESO (R6, R7)
└── cluster/                 # novo: auth Kubernetes ligado ao cluster atual (R6)
scripts/
├── cluster.sh               # up | stop | recreate | purge (R4, R11)
├── github-mirror.sh         # registra a deploy key no payin-gitops (R9)
├── corp.sh                  # purge também apaga o cluster
├── tofu.sh                  # + checa o payin-gitops; aplica cluster se existir
└── lib/paths.sh             # + nome do cluster, portas
Taskfile.yml                 # up, down mudam; + cluster:up, cluster:stop, cluster:recreate, github:mirror
README.md                    # ordem dos comandos, endereços, login no Argo CD, recriação
```

Fora deste repositório: repositório `payin-gitops` no GitHub (aprovação), roadmap e fechamento da F1
no `payin-architecture`, convenções §1 (endereços do cluster) e §5 (novos caminhos no cofre).

**Structure Decision**: o conteúdo inicial do `gitops` nasce em `cluster/gitops/` neste repositório,
para ser revisado no PR de implementação. Depois do primeiro push ao `payin-gitops`, a fonte passa a
ser o projeto `gitops` do GitLab, e a pasta sai do `payin-infra` no mesmo PR, com uma nota no README.
Assim não há duas fontes para o mesmo conteúdo.
