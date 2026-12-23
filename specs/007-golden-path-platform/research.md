# Research: Peças do golden path

Consultas e testes em 2026-12-22. O que não foi executado está marcado **a confirmar**.

## R1. Versões

| Peça | Versão | Observação |
|---|---|---|
| Docker-in-Docker | `docker:29.10.2-dind` | testado num pod: `postgres:18.7` em 12 s, cgroup v2, overlayfs |
| JDK do CI e da imagem | Temurin `25.0.5.1_2` | o mesmo do `mise.toml` |
| Gradle | 9.9.4 | o mesmo do `mise.toml` |
| Alpine dos jobs de script | 3.25.1 | |
| Helm | `alpine/helm:4.3.3` | o mesmo do `mise.toml` |
| Trivy, Semgrep, Gitleaks | 0.77.0, 1.190.0, v8.30.1 | |
| kubeconform, markdownlint-cli2 | v0.8.0, v0.25.0 | |

## R2. Runner de integração

- Segundo release do chart do Runner, com runner de grupo próprio, tag `integration`, sem jobs não
  marcados e `privileged`. Um `[[runners]]` só não separa: privilégio vale para todos os jobs dele.
- O DinD roda como serviço do job, sem TLS, acessível só dentro do pod.
- Cache: pasta do nó montada em `/cache` nos dois runners. PVC `ReadWriteOnce` prenderia todos os jobs a um nó.

## R3. Registry visto pelos nós

- Os pods resolvem `registry.localtest.me` pelo CoreDNS. O containerd dos nós usa o DNS do Docker, que
  devolveria `127.0.0.1`. Solução: alias `registry.localtest.me` do Traefik na rede `kind`.
- Os nós já confiam na CA local. A credencial é um *deploy token* do grupo `payin`, só `read_registry`,
  em `kv/platform/registry` (Argo CD) e `kv/<amb>/registry` (`imagePullSecrets`).

## R4. Templates de CI

- `include:project` com `ref` na tag e `spec:inputs`. O YAML não carrega scripts, então o job clona o
  `ci-templates` na mesma tag com o `CI_JOB_TOKEN`, liberado na lista de projetos do `ci-templates`.
- Rejeitado: script embutido no YAML, impossível de testar fora do GitLab.
- `spec-check` em Bash, com `git` e `jq`; "feature entregue" é a que já
  está na **branch de destino**: só entra lá com tarefas e checklists fechados.

## R5. Versão e entrega

- Sem ferramenta nova: um script lê os Conventional Commits desde a última tag `vX.Y.Z` (`feat` sobe
  minor, `fix`/`perf` patch, `!`/`BREAKING CHANGE` major; em `0.x`, major vira minor). O texto da release usa a API de changelog do GitLab.
- Jib publica com as tags da versão e do SHA e grava o digest em `build/jib-image.digest`.
- O robô é um token de projeto do `gitops` (papel Developer, escopo `api`), em variável mascarada e
  protegida do grupo `services`.

## R6. Chart `service-base`

- Chart de aplicação, não de biblioteca: cada serviço declara só valores, como pede a ADR-0008.
- Recursos: Deployment, Service, ServiceAccount, HTTPRoute, SecurityPolicy (JWT), PDB, HPA opcional e
  ExternalSecret por entrada; as NetworkPolicies são as do ambiente. OTel por variáveis de ambiente padrão; não há Prometheus Operator, então não há ServiceMonitor.
- JWKS: o Envoy busca `https://sso.localtest.me/realms/payin/...`; o `Backend` com a CA local já é usado pelo SigNoz (006).
  Aqui ele nasce no chart, um por serviço: sem uma rota que a use, a `BackendTLSPolicy` fica sem status e o Argo CD
  nunca a dá por saudável.

## R7. Aplicações de serviço

- `ApplicationSet` que combina `app.yaml` e `image.yaml` de `services/<nome>/<ambiente>`: a aplicação só nasce com a primeira imagem. Fontes: chart OCI na versão indicada e os valores da pasta.
- `cluster.sh` já espera todas as aplicações, inclusive as geradas.

## R8. Preset

- Templates com estratégia `append`; comando de checklist com `wrap` (`{CORE_TEMPLATE}`), formatos do Spec Kit 1.5.1.
- Instalação pela URL do arquivo da tag. Projetos do grupo são `internal`: a URL exige login. Adotado o plano B: o script baixa
  o conteúdo da tag pela API e instala com `--dev`, sem token em URL.

## R9. Ferramentas fora do repositório (#15)

- Link `~/.config/mise/conf.d/payin.toml` → `mise.toml` do `payin-infra`: vale em qualquer pasta, sem copiar versões.

## R10. Recursos

- Runner de integração em repouso: ~64 MiB. Job de build: até 3 GiB; DinD: até 2 GiB. Um job de integração por vez;
  no runner comum, no máximo 3 jobs. Pico estimado de 4 GiB sobre os 12,2 GiB medidos na F2.

## Constatado na implementação

- O registry delega o login ao GitLab: os nós precisam também do nome `gitlab.localtest.me`, não só do registry.
- Dois pipelines simultâneos da `main` calculavam a mesma versão. A partir da `ci-templates` v1.0.4, cada merge tem número
  próprio, e um pipeline antigo não volta a versão do ambiente.
- O compilador do Kotlin em processo à parte levava o job de integração acima de 3 GiB; o template o roda no Gradle.
- O log de acesso padrão do Envoy Gateway traz a query string. O `gitops` agora define o formato sem ela.
