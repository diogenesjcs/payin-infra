# Data Model: Cluster local com GitOps e fechamento da F1

**Feature**: [spec.md](spec.md) · **Plano**: [plan.md](plan.md)

## Cluster

| Campo | Valor |
|---|---|
| Nome | `payin` (contexto `kind-payin`) |
| Nós | `payin-control-plane`, `payin-worker` (borda, `ingress-ready=true`), `payin-worker2` |
| Imagem | `kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5` |
| Portas no host | `127.0.0.1:8443` → NodePort 30443 do worker de borda; `127.0.0.1:6443` → API |
| Estados | inexistente → (`cluster:up`) no ar ⇄ (`cluster:stop` / `cluster:up`) parado; qualquer → (`cluster:recreate`) no ar; qualquer → (`down:purge`) inexistente |

## Aplicação do Argo CD

| Aplicação | Namespace | Origem | Onda |
|---|---|---|---|
| `root` | `argocd` | `apps/` do `gitops` | — |
| `argocd` | `argocd` | chart `argo-cd` 10.20.12 + `values/argocd.yaml` | -1 |
| `cert-manager` | `cert-manager` | chart v1.21.4 + `values/cert-manager.yaml` | -1 |
| `envoy-gateway` | `envoy-gateway-system` | chart 1.10.1 + `values/envoy-gateway.yaml` | -1 |
| `external-secrets` | `external-secrets` | chart 2.15.0 + `values/external-secrets.yaml` | -1 |
| `platform` | vários | `platform/` | 0 |
| `gitlab-runner` | `gitlab-runner` | chart 0.96.0 + `values/gitlab-runner.yaml` | 1 |
| `environments` | `payin-dev`, `payin-hml` | `environments/` | 1 |

Estado esperado de todas: *Synced* e *Healthy*.

## Ambiente

| Campo | `payin-dev` | `payin-hml` |
|---|---|---|
| Quota | cpu 4, memória 6Gi (requests), 8Gi (limits), 40 pods | igual |
| LimitRange | request 100m/128Mi, limite 500m/512Mi | igual |
| NetworkPolicies | `default-deny`, `allow-dns`, `allow-same-namespace`, `allow-from-gateway` | igual |
| Store do cofre | `openbao-dev` (lê `kv/data/dev/*`) | `openbao-hml` (lê `kv/data/hml/*`) |

## Caminhos novos no OpenBao

| Caminho | Campos | Escrito por | Lido por |
|---|---|---|---|
| `kv/platform/ca` | `tls.crt`, `tls.key` | módulo `openbao` | ESO → `Secret` `payin-ca` (cert-manager) e `ConfigMap` da CA |
| `kv/platform/argocd/repo` | `username`, `password` | módulo `gitlab` (deploy token) | bootstrap e ESO → `Secret` de repositório |
| `kv/platform/gitlab-runner/token` | `value` | módulo `gitlab` (runner) | ESO → `Secret` do Runner |
| `kv/platform/argocd/oidc-client-secret` | `value` | F1.2 | ESO → `argocd-secret` |
| `kv/dev/exemplo` | `value` | teste do quickstart | `ExternalSecret` de exemplo |

## Papéis do auth Kubernetes

| Papel | Service account (namespace) | Política |
|---|---|---|
| `eso-platform` | `external-secrets` (`external-secrets`) | leitura de `kv/data/platform/*` |
| `eso-dev` | `external-secrets` (`external-secrets`) | leitura de `kv/data/dev/*` |
| `eso-hml` | `external-secrets` (`external-secrets`) | leitura de `kv/data/hml/*` |

Os três papéis usam a mesma SA; a separação vem dos `ClusterSecretStore`s, que só aceitam
`ExternalSecret`s dos namespaces certos (`conditions.namespaceSelector`).

## Espelho

| Campo | Valor |
|---|---|
| Origem | `payin/platform/gitops` (GitLab), só ramos protegidos |
| Destino | `ssh://git@github.com/<dono>/payin-gitops.git` (público) |
| Chave | gerada pelo GitLab; pública registrada como *deploy key* com escrita |
| Host keys | ed25519 do `github.com`, de `https://api.github.com/meta` |
