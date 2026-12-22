# Research: Cluster local com GitOps e fechamento da F1

Consultas feitas em 2026-12-22: releases no GitHub (`gh api repos/<org>/<repo>/releases`), índices dos
charts (`helm search repo --versions`, `helm show chart oci://...`) e o schema do provider do GitLab
19.7.0 (`tofu providers schema -json`).

## R1. Versões

| Peça | Versão | Por quê |
|---|---|---|
| kind (CLI) | 0.33.0 | já fixado no `mise.toml` (F0) |
| Imagem do nó | `kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5` | imagem padrão do kind 0.33.0, digest das notas da release; `kubectl` 1.38 está dentro do desvio de ±1 |
| Argo CD | chart `argo/argo-cd` 10.20.12 (app v3.6.6) | linha 3.6 atual; o chart ainda não publicou a 3.6.7 |
| Envoy Gateway | chart `oci://docker.io/envoyproxy/gateway-helm` 1.10.1 | patch da linha atual |
| cert-manager | chart `jetstack/cert-manager` v1.21.4 | a v1.22.0 saiu em 2026-12-17; fica-se no patch mais recente da linha anterior |
| External Secrets | chart `external-secrets/external-secrets` 2.15.0 | a 3.0.0 (major) saiu em 2026-12-18; fica-se na última 2.x |
| GitLab Runner | chart `gitlab/gitlab-runner` 0.96.0 (app 19.7.0) | mesma versão do GitLab da F1.2 |

Majors com menos de 30 dias ficam para a próxima atualização (Fn.0 da fase seguinte).

## R2. Configuração do kind

- Nome `payin`; `networking.apiServerAddress: 127.0.0.1`, porta da API fixa `6443` (menos surpresa
  que porta aleatória ao religar).
- Nós: `control-plane`, `worker` (rótulo `ingress-ready=true`, `extraPortMappings` 30443 → `127.0.0.1:8443`)
  e `worker`.
- O Envoy Gateway publica o `Gateway` num `Service` `NodePort` fixo 30443, com `nodeSelector` no
  worker de borda. Sem LoadBalancer (ADR-0004).
- CA local: `extraMounts` de `~/.payin/ca/rootCA.pem` em `/usr/local/share/ca-certificates/payin-ca.crt`
  e `update-ca-certificates` + reinício do containerd por `docker exec` depois da criação (pull de
  imagens do registry corporativo, que vem na F3).
- Rejeitado: `extraPortMappings` direto na 443 do nó (conflita com o Traefik, ADR-0037).

## R3. Rede entre os planos

- O Traefik entra também na rede Docker `kind`, com o alias `payin-edge`. O OpenBao entra na mesma
  rede para alcançar a API do cluster (`https://payin-control-plane:6443`).
- CoreDNS: `rewrite name regex (gitlab|registry|sso|vault|mail)\.localtest\.me payin-edge answer auto`
  antes do `forward`. O CoreDNS do kind encaminha ao DNS do Docker, que resolve `payin-edge` na rede
  `kind`. O ConfigMap é aplicado pelo script de bootstrap (é do kubeadm, não do Argo CD).
- Hosts do próprio cluster (`argocd.localtest.me`) não precisam de reescrita para os fluxos deste bloco
  (o Argo CD fala com o Keycloak, não consigo mesmo).
- Rejeitado: `host.docker.internal` (depende do Docker Desktop e passa pelo host sem necessidade).

## R4. Bootstrap e GitOps

- `scripts/cluster.sh up`: pré-voo → `kind create` (se não existe) ou `docker start` dos nós (se
  parado) → CA e CoreDNS → `tofu` do módulo `cluster` (R6) → `helm install` do Argo CD com valores
  mínimos → segredo de repositório → `Application` `root` → espera todas as aplicações
  *Synced/Healthy* (limite `CLUSTER_WAIT_TIMEOUT`, padrão 900 s).
- Repositório `gitops` (projeto `payin/platform/gitops`), layout:
  - `bootstrap/root.yaml`: `Application` `root` → `apps/`.
  - `apps/*.yaml`: uma `Application` por peça, multi-source (chart oficial + `values/<peça>.yaml` do
    próprio repositório via `$values`), com `syncPolicy.automated` (`prune`, `selfHeal`) e
    `retry` com backoff.
  - `values/`: valores dos charts.
  - `platform/`: `ClusterIssuer`, `Gateway`, `ClusterSecretStore`s, `HTTPRoute` e `ExternalSecret`s
    do Argo CD e do Runner.
  - `environments/payin-dev`, `environments/payin-hml`: namespace, `ResourceQuota`, `LimitRange`,
    NetworkPolicies, `ExternalSecret` de exemplo (só dev).
- Ondas (`argocd.argoproj.io/sync-wave`): charts com CRDs em `-1`, `platform/` em `0`, ambientes em `1`.
- O Argo CD gere a si mesmo (`apps/argocd.yaml` com os mesmos valores do bootstrap e mais SSO).
- Rejeitado: instalar tudo por `helm` no script (sem GitOps); ApplicationSet (desnecessário com 7 apps).

## R5. Credenciais do Argo CD

- Leitura do repositório: `gitlab_deploy_token` (escopo `read_repository`) no projeto `gitops`, criado
  pelo módulo `gitlab`, gravado em `kv/platform/argocd/repo` (campos `username`, `password`). No
  bootstrap o script cria o `Secret` de repositório lendo o OpenBao; depois um `ExternalSecret`
  assume o mesmo `Secret`.
- SSO: OIDC direto no Argo CD (`oidc.config`, sem Dex), `issuer` do realm `corp`, client `argocd`,
  `clientSecret` de `kv/platform/argocd/oidc-client-secret` via `ExternalSecret` em
  `argocd-secret`, `rootCA` com a CA local, escopo `groups`.
- RBAC: `g, platform-admins, role:admin`; `policy.default: role:readonly`; `admin.enabled: false`
  depois que o SSO está *Healthy*.
- Rejeitado: Dex (componente a mais sem ganho, o Keycloak já é OIDC).

## R6. Auth Kubernetes do OpenBao e External Secrets

- Novo módulo `tofu/cluster`, aplicado pelo `cluster.sh` depois de cada criação do cluster (a CA do
  cluster muda a cada recriação): `vault_kubernetes_auth_backend_config` com `kubernetes_host`
  `https://payin-control-plane:6443` e a CA lida de `kubectl config view --raw`, sem
  `token_reviewer_jwt` (o OpenBao usa o JWT do próprio cliente; a SA do ESO recebe
  `system:auth-delegator`).
- Papéis: `eso-platform` (SA do ESO em `external-secrets`, política leitura de `kv/data/platform/*`),
  `eso-dev` e `eso-hml` (leitura de `kv/data/dev/*` e `kv/data/hml/*`). Um `ClusterSecretStore` por
  papel (`openbao-platform`, `openbao-dev`, `openbao-hml`), com `namespaceSelector` para que só o
  namespace certo use cada um.
- `caProvider` dos stores aponta para um `ConfigMap` com a CA local (criado no bootstrap, depois
  gerido pelo Argo CD a partir de um `ExternalSecret` de `kv/platform/ca`).
- Estado do módulo `cluster` em `~/.payin/tofu/cluster/`, criptografado como os outros; o
  `tofu:apply` geral o pula se o cluster não existe.

## R7. CA no cert-manager

- `kv/platform/ca` com `tls.crt` e `tls.key` da CA local (lidos de `~/.payin/ca/` pelo módulo
  `openbao`, gravados no estado criptografado). `ExternalSecret` em `cert-manager` cria o `Secret`
  `payin-ca`; `ClusterIssuer` `payin-ca` do tipo CA.
- O `Gateway` `payin` (namespace `envoy-gateway-system`) tem um listener HTTPS com certificado
  curinga `*.localtest.me` emitido pelo `ClusterIssuer`. `HTTPRoute`s de cada ferramenta se
  ligam a ele.
- Risco aceito localmente: a chave da CA passa a existir no OpenBao e num `Secret` do cluster.

## R8. GitLab Runner

- `gitlab_user_runner` (`runner_type = instance_type`, `tag_list = ["kubernetes"]`, `untagged = true`)
  no módulo `gitlab`; token gravado em `kv/platform/gitlab-runner/token`.
- Chart com `runners.secret` apontando para o `Secret` do `ExternalSecret`, executor Kubernetes no
  namespace `gitlab-runner`, `requests/limits` padrão por job, `certsSecretName` com a CA local para
  falar com `https://gitlab.localtest.me`.
- Pipeline de prova: `.gitlab-ci.yml` mínimo no projeto `ci-templates` (job que imprime o hostname do
  pod), disparado por API no teste.

## R9. Espelho e restauração do gitops

- `gitlab_project_push_mirror` com `auth_method = "ssh_public_key"`,
  `url = "ssh://git@github.com/<dono>/payin-gitops.git"`, `host_keys` fixadas a partir de
  `https://api.github.com/meta` (`ssh_keys`), `only_protected_branches = true`.
- A chave pública vem do data source `gitlab_project_mirror_public_key`; `scripts/github-mirror.sh`
  registra a chave como *deploy key* com escrita (`gh repo deploy-key add --allow-write`), só depois
  da aprovação da pessoa para criar o repositório.
- Restauração: o projeto `gitops` passa a ser criado com `import_url =
  "https://github.com/<dono>/payin-gitops.git"` (público, sem credencial) quando o repositório existe;
  `tofu.sh` confere a existência e passa `TF_VAR_gitops_import=true`. Sem o repositório, o projeto
  nasce com README como hoje.
- Primeira vez: o conteúdo inicial do `gitops` é empurrado ao `payin-gitops` (repositório novo,
  aprovado), e o projeto `gitops` do GitLab, hoje só com README de teste, é recriado por import. A
  partir daí, mudanças entram por MR no GitLab e o espelho leva ao GitHub.
- Rejeitado: token fine-grained (decisão da pessoa); provider do GitHub no OpenTofu (exigiria token).

## R10. Ambientes

- `ResourceQuota` por namespace: `requests.cpu 4`, `requests.memory 6Gi`, `limits.memory 8Gi`,
  `pods 40`. `LimitRange` padrão `100m/128Mi` de request, `500m/512Mi` de limite.
- NetworkPolicies: `default-deny` (ingress e egress), `allow-dns` (UDP/TCP 53 para `kube-system`),
  `allow-same-namespace`, `allow-from-gateway` (ingress do namespace do Envoy Gateway).
- O CNI padrão do kind (kindnet) aplica NetworkPolicy desde o kind 0.24 (kube-network-policies).

## R11. Comandos

- `task up` = `up:corp` + `cluster:up`; `task down` = `cluster:stop` + `down` do compose;
  `task cluster:up`, `task cluster:stop`, `task cluster:recreate` (com confirmação, apaga só o
  cluster); `task down:purge` também apaga o cluster.
- `task github:mirror` registra a *deploy key* (aprovação antes da primeira execução).

## R12. Memória estimada

Três nós do kind com os componentes ~1,5 GiB; Argo CD ~500 MiB; Envoy Gateway + Envoy ~200 MiB;
cert-manager ~100 MiB; External Secrets ~100 MiB; Runner ~60 MiB. Total do cluster ~2,5 GiB, somando
~6 GiB com o plano corporativo. Medido e registrado no fechamento (SC-005).

## Notas da implementação (2026-12-22)

Diferenças em relação ao planejado, todas medidas nos cenários do quickstart:

| Ponto | Planejado | Implementado | Por quê |
|---|---|---|---|
| WSL | Sem requisito de versão | WSL 3.x (kernel 6.x, cgroup v2), atualizado com aprovação | No WSL 2.2 (kernel 5.15) o kindnet não aplica NetworkPolicy (nftables "operation not supported") e o kubelet 1.37 recusa cgroup v1 |
| Traefik | `mem_limit` 128m | 256m | Com cgroup v2 o cache do binário conta no limite e o healthcheck estourava o tempo |
| CA para ESO e Argo CD (R5, R6) | `ConfigMap` assumido depois por `ExternalSecret`; `rootCA` no `oidc.config` | `ConfigMap`s `payin-ca` e `argocd-tls-certs-cm` criados pelo `cluster.sh` a cada subida; o servidor do Argo CD monta a CA em `/etc/ssl/certs` | A CA é da estação e o `gitops` é público: nada dela entra no Git. Runner e cert-manager leem de `kv/platform/ca` |
| Reconciliação do Argo CD | Padrão (120 s) | 60 s | Com o padrão, MR → cluster levou 333 s, acima dos 5 min do US2-2; com 60 s, 150 s |
| Exemplo de `payin-dev` | Criado pelo teste | `kv/dev/exemplo` semeado pelo `tofu/openbao` (mudanças ignoradas) | Sem o caminho, o `ExternalSecret` fica com erro e o `cluster:up` não termina |
| Import do `gitops` (R9) | `import_url` | Também `import_sources = ["git"]` na instância e `initialize_with_readme` nulo no import | O GitLab vem com import por URL desligado (403); o provider recusa os dois atributos juntos |
| Chart do Envoy Gateway | — | Repositório OCI declarado no `gitops` (`apps/repo-envoyproxy.yaml`, sem credencial) | O Argo CD precisa do repositório OCI registrado |
| Login de administrador | `admin.enabled: false` depois do SSO | Desligado desde a primeira sincronização da aplicação `argocd` | O SSO funcionou na primeira sincronização |
