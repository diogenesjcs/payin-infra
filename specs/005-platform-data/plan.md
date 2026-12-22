# Implementation Plan: Dados da plataforma no cluster

**Branch**: `005-platform-data` | **Date**: 2026-12-22 | **Spec**: [spec.md](./spec.md)

**Etapa**: F2.1 ([issue #20](https://github.com/diogenesjcs/payin-architecture/issues/20))

## Summary

Três operadores entram no `gitops` como aplicações de plataforma: CloudNativePG, Strimzi e Apicurio
([R2](research.md#r2-onde-cada-peça-roda)). Cada ambiente ganha uma aplicação `data-<ambiente>` com:

- um cluster PostgreSQL de 2 instâncias, bancos e roles por código e um pooler ([R3](research.md#r3-postgresql-e-bancos-por-código));
- um Kafka KRaft (1 nó em dev, 3 em hml) com tópicos e usuários por CRD ([R4](research.md#r4-kafka));
- um Apicurio Registry guardado no PostgreSQL, com login pelo Keycloak e escrita pela conta de serviço
  dos pods do ambiente ([R5](research.md#r5-apicurio-registry));
- um Valkey com senha ([R6](research.md#r6-valkey)).

Todas as senhas nascem no OpenTofu (`random_password` no módulo `openbao`), ficam em `kv/<amb>/...` e
chegam ao namespace pelo External Secrets. O módulo `keycloak` ganha os clients do Apicurio. O
`Gateway` ganha os listeners `*.dev.localtest.me` e `*.hml.localtest.me` ([R8](research.md#r8-borda)),
e as NetworkPolicies dos ambientes ganham três liberações estreitas ([R7](research.md#r7-rede)).

Uma prova em Go, rodada como `Job` por `task data:probe`, exercita schema, Avro, banco e Valkey em
cada ambiente ([R9](research.md#r9-prova-ponta-a-ponta)).

## Technical Context

**Language/Version**: Bash 5, Taskfile v3, HCL (OpenTofu 1.13.12), YAML (manifestos, Helm values,
kustomize), Go (prova, imagem construída em contêiner)

**Primary Dependencies**: charts CloudNativePG 0.30.0, Strimzi 1.4.0, Valkey 1.1.1; manifesto do
operador Apicurio 3.4.1; Kafka 4.4.0; PostgreSQL 19 por digest ([R1](research.md#r1-versões));
provider novo `hashicorp/random` no módulo `openbao`

**Storage**: volumes `local-path` do kind (descartados na recriação); senhas no OpenBao; schemas no
PostgreSQL do ambiente

**Testing**: cenários do [quickstart.md](quickstart.md); `task data:probe` por ambiente; login no
Apicurio pelo navegador da pessoa

**Target Platform**: cluster kind `payin` da F1.3 (WSL 3.x, Docker Desktop)

**Project Type**: repositório de infraestrutura + repositório GitOps

**Performance Goals**: `task cluster:recreate` < 15 min com os dados (SC-002)

**Constraints**: nenhum segredo no Git (o `gitops` é público); nada exposto fora do cluster além do
Apicurio; ambientes isolados; memória total abaixo de 20 GB

**Scale/Scope**: 3 operadores, 2 ambientes × 4 peças de dados, 2 clients no Keycloak, 10 caminhos no
cofre, 1 programa de prova

## ADRs aplicáveis

| ADR | Como se aplica |
|---|---|
| [0013](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0013-segredos-com-openbao-e-external-secrets.md) | Senhas no OpenBao, entregues pelo External Secrets |
| [0014](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0014-postgresql-com-cloudnativepg.md) | CloudNativePG, 1 primário + 1 réplica por ambiente, um banco por serviço, PgBouncer; backups ficam para a F4 (S3) |
| [0015](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0015-mensageria-kafka-strimzi.md) | Strimzi KRaft, 1 broker em dev e 3 em hml, `KafkaTopic`/`KafkaUser` no `gitops`, nomes `payin.<domínio>.<evento>.v<N>` |
| [0016](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0016-schemas-de-eventos-avro-apicurio.md) | Avro + Apicurio, `BACKWARD` padrão; `contracts/events` e `schema-check` ficam para a F3 |
| [0017](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0017-cache-e-deduplicacao-com-valkey.md) | Valkey, 1 instância por ambiente |
| [0009](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0009-borda-gateway-api-envoy-gateway.md) | Listeners por ambiente no `Gateway` compartilhado; `HTTPRoute` do Apicurio |
| [0011](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0011-identidade-com-keycloak.md) | Login no Apicurio pelo realm `corp`, papéis pelos grupos |
| [0027](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0027-ambientes-branching-e-promocao.md) | Peças por ambiente em `payin-dev` e `payin-hml`; mudanças por MR no `gitops` |
| [0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md) | Versões fixadas no plano e no código |
| [0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md) | Bloco = feature; critério de pronto da F2 |

## Consumo de recursos

Detalhe em [R10](research.md#r10-quotas-e-memória): acréscimo estimado de ~5,3 GiB, total de
~12 GiB com a F1, abaixo do gatilho de 20 GB. A quota de `payin-hml` sobe para 8Gi/12Gi por causa dos
3 nós de Kafka. Medição no fechamento (SC-005).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Princípio | Verificação | Resultado |
|---|---|---|
| I. Tudo como código | Operadores e instâncias no `gitops`; senhas e clients no OpenTofu; prova no `payin-infra` | ✔ |
| II. Recriável sem passos manuais | `cluster:recreate` traz tudo de volta; dados de teste voltam pela prova | ✔ |
| III. Nenhum segredo no Git | Senhas só no OpenBao e em `Secret`s do External Secrets; o `gitops` só referencia | ✔ |
| IV. Versões fixadas no código | Charts, manifesto do Apicurio por tag, imagem do PostgreSQL por digest | ✔ |
| V. Decisões vêm das ADRs | Ferramentas das ADRs 0014–0017; escolhas locais nas clarificações e no research | ✔ |
| VI. Verificável por comando | Quickstart e `task data:probe`; só o login no navegador é manual | ✔ |
| VII. Orçamento de recursos | Estimativa por componente, quota ajustada, medição no fechamento | ✔ |

Reavaliação após a fase 1: sem mudanças. **Gate aprovado**, com as exceções abaixo.

## Complexity Tracking

| Exceção | Por que é necessária | Alternativa mais simples rejeitada |
|---|---|---|
| Saída TCP 6443 liberada para os ambientes | Instance manager do CloudNativePG, Entity Operator e TokenReview do Apicurio falam com a API | Rodar essas peças fora dos ambientes: o operador exige que fiquem junto das instâncias |
| Saída 443 para fora do cluster nos pods do Apicurio | O Apicurio busca as chaves do Keycloak pela borda corporativa | Desligar o login: viola a clarificação; `ipBlock` da rede `kind`: sub-rede não fixa |
| Operador do Apicurio por manifesto remoto + kustomize | O operador 3 não tem chart; o manifesto traz `PLACEHOLDER_NAMESPACE` | Copiar ~7.600 linhas para o `gitops`: duplicação a cada versão |
| Imagem da prova carregada com `kind load` | Os nós ainda não puxam do registry do GitLab (F3) | Publicar num registry público: publica algo novo fora do projeto |

## Project Structure

### Documentation (this feature)

```text
specs/005-platform-data/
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

### Source Code

```text
payin-infra/
├── tofu/openbao/data.tf          # random_password e kv/<amb>/{prova,apicurio,valkey,ca} (R3–R6)
├── tofu/openbao/versions.tf      # + hashicorp/random
├── tofu/keycloak/main.tf         # + clients apicurio-ui e apicurio-api (R5)
├── tests/data-probe/             # programa Go, Dockerfile e Job (R9)
├── scripts/data-probe.sh         # build, kind load, Job, log
├── Taskfile.yml                  # + data:probe
└── README.md                     # endereços, como declarar banco/tópico/usuário, rotação

gitops/ (GitLab payin/platform/gitops, por MR)
├── apps/{cnpg,strimzi,apicurio-operator}.yaml           # onda 0
├── apps/data-{dev,hml}.yaml                             # onda 2
├── values/{cnpg,strimzi}.yaml, values/argocd.yaml       # + saúde Lua (R11)
├── platform/apicurio-operator/kustomization.yaml        # manifesto remoto + patches
├── platform/envoy-gateway/gateway.yaml                  # + listeners e certificados por ambiente
├── environments/payin-{dev,hml}/network-policies.yaml   # + 3 políticas (R7)
├── environments/payin-hml/limits.yaml                   # quota 8Gi/12Gi
└── data/payin-{dev,hml}/                                # pg, databases, pooler, kafka, topics, users,
                                                         # registry, httproute, valkey, externalsecrets
```

Fora destes repositórios: convenções §1 (`schemas.<amb>.localtest.me`), §3 (namespaces dos operadores)
e §5 (caminhos novos) no `payin-architecture`.

**Structure Decision**: as instâncias de dados ficam em `data/payin-<amb>/`, separadas de
`environments/`, para que cada ambiente tenha uma aplicação de dados própria e uma falha de dados não
derrube o estado do ambiente. Os manifestos entram por MRs no GitLab (fonte do `gitops` desde a F1.3),
listados no PR de implementação.
