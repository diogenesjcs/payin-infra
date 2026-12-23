# payin-infra

Infraestrutura como código de um laboratório de pagamentos *pay-in* que roda numa única máquina, com fidelidade corporativa: estação de trabalho, plano corporativo (GitLab, Keycloak, OpenBao) e Kubernetes local.

As decisões de arquitetura, o roadmap e as convenções ficam em [payin-architecture](https://github.com/diogenesjcs/payin-architecture).

## Estado

| Fase | Conteúdo | Estado |
|---|---|---|
| F0 | Estação de trabalho: ferramentas fixadas, `task tools`, `task doctor` | concluída |
| F1 | Plataforma: plano corporativo, cluster kind com GitOps, espelho no GitHub | concluída |
| F2 | Dados e telemetria: PostgreSQL, Kafka com Apicurio e Valkey (F2.1); SigNoz com OTel Collector (F2.2) | concluída |
| F3 | Golden path: templates de CI, chart, preset, `kotlin-commons` e `hello-kotlin` | concluída |
| F4+ | Domínio pay-in | — |

## Requisitos

| Item | Valor |
|---|---|
| Sistema | Windows 11 com 32 GB de RAM |
| Docker | Docker Desktop com backend WSL2 e integração ligada para a distro |
| WSL | 3.x (kernel 6.x, cgroup v2): `wsl --update`. O WSL 2.2 (kernel 5.15) não aplica NetworkPolicy no cluster e usa cgroup v1, que o Kubernetes 1.37 recusa |
| Distro | `Ubuntu-24.04` no WSL2, com um usuário comum (não root) |
| Memória do WSL | `%UserProfile%\.wslconfig` com `memory=24GB` e `swap=8GB` |
| Disco | Cerca de 5 GB livres na distro |

## Preparar uma distro limpa

Tudo abaixo roda **dentro da distro**, como usuário comum.

```bash
# 1. Pacotes básicos (já vêm na imagem oficial; o comando só confirma)
sudo apt-get update && sudo apt-get install -y git curl

# 2. Clone (repositório público, sem autenticação)
mkdir -p ~/src && cd ~/src
git clone https://github.com/diogenesjcs/payin-infra.git
cd payin-infra

# 3. Primeira instalação: mise na versão fixada e todas as ferramentas
./scripts/bootstrap.sh

# 4. Shell novo, com as ferramentas no PATH
exec bash
cd ~/src/payin-infra

# 5. Diagnóstico
task doctor
```

`task doctor` termina com `todos os N itens passaram`. Daqui em diante, `task tools` reinstala o que faltar e pode ser rodado quantas vezes quiser.

### Entradas que só você fornece

| Quando | O quê |
|---|---|
| Passo 1 | Senha do `sudo` |
| Depois do passo 5, para publicar no GitHub | `gh auth login --hostname github.com --git-protocol https --web` e `gh auth setup-git` |
| Primeiro uso do Claude Code | Login com `claude` |

## Comandos

| Comando | O que faz |
|---|---|
| `task tools` | Instala o mise fixado e as ferramentas do [`mise.toml`](mise.toml). Idempotente, sem `sudo` |
| `task doctor` | Verifica versões, memória, portas e Docker. Somente leitura; código diferente de zero se algo falhar |

As versões ficam no [`mise.toml`](mise.toml) e a do mise em [`scripts/bootstrap.sh`](scripts/bootstrap.sh). Atualizar uma ferramenta é trocar a versão ali e rodar `task tools`.

## Plano corporativo

Borda HTTPS, Mailpit, GitLab, Keycloak e OpenBao em compose, configurados por OpenTofu
([spec 002](specs/002-corp-edge/spec.md), [spec 003](specs/003-corp-tools/spec.md)). Rode na ordem:

```bash
task secrets:init        # senhas e segredos em ~/.payin/secrets (nunca sobrescreve)
task ca:init             # CA local em ~/.payin/ca, confiada na distro (usa sudo)
task ca:trust-windows    # entrada sua: o Windows pede confirmação para confiar na CA
task up:corp             # sobe tudo e espera ficar pronto (primeira vez: alguns minutos)
task vault:init          # só na primeira vez: inicializa o OpenBao
task tofu:apply          # configura Keycloak, OpenBao e GitLab; rodar de novo não muda nada
```

| Endereço | O que é |
|---|---|
| `https://gitlab.localtest.me` | GitLab; botão "Keycloak" para entrar pelo SSO |
| `https://registry.localtest.me` | Container Registry do GitLab |
| `ssh://git@gitlab.localtest.me:2222` | Git por SSH |
| `https://sso.localtest.me` | Keycloak; realms `corp` (pessoas e ferramentas) e `payin` (API) |
| `https://vault.localtest.me` | OpenBao |
| `https://mail.localtest.me` | Mailpit; recebe os e-mails do GitLab e os alertas do SigNoz |
| `https://edge.localtest.me` | Painel da borda, somente leitura |
| Outro `*.localtest.me` | Repassado por SNI ao gateway do cluster em `127.0.0.1:8443` |

| Comando | O que faz |
|---|---|
| `task down` | Para o cluster e o plano; cluster e volumes continuam |
| `task tofu:plan` | Mostra o que o `tofu:apply` mudaria, sem aplicar |
| `task gitlab:token` | Recria o token de administração do GitLab (o `tofu:apply` já faz quando falta ou está perto de vencer) |
| `task down:purge` | Apaga o cluster e os volumes do plano, depois de você digitar `payin-corp`. Move o estado do OpenTofu e os segredos produzidos para `~/.payin/purged/<data-hora>/` |
| `task ca:untrust-windows` | Remove a CA das raízes confiáveis do Windows |

### Login de teste

| Usuário | Grupos | Senha |
|---|---|---|
| `teste-dev` | `payin-devs` | `~/.payin/secrets/keycloak-teste-dev-password` |
| `teste-oncall` | `payin-devs`, `payin-oncall` | `~/.payin/secrets/keycloak-teste-oncall-password` |
| `teste-admin` | `platform-admins` (administrador do GitLab) | `~/.payin/secrets/keycloak-teste-admin-password` |
| `teste-externo` | nenhum (deve ser barrado no SigNoz) | `~/.payin/secrets/keycloak-teste-externo-password` |

O root do GitLab (`~/.payin/secrets/gitlab-root-password`) é o acesso de emergência. Quem entrou
pelo SSO não entra mais por senha local.

### O que vale só localmente

- **Chave do OpenBao no disco:** a chave de abertura (uma parte só) e o token raiz ficam em
  `~/.payin/secrets/`, e o `task up:corp` abre o cofre sozinho. Isso é aceitável só aqui; num
  ambiente real, a abertura usaria KMS ou várias pessoas.
- **Limites do GitLab CE:** a aprovação de MR é possível, mas não obrigatória, e administrador por
  grupo do SSO é recurso pago. Os membros de `platform-admins` são pré-criados pelo OpenTofu e
  ligados no primeiro login pelo e-mail.
- **Rede:** tudo escuta só em `127.0.0.1`. Com o plano no ar, `task doctor` acusa as portas 80,
  443 e 2222 como ocupadas, e isso é esperado.
- **Certificado da borda:** o `task up:corp` reemite quando falta, quando vem de outra CA ou quando
  vence em menos de 30 dias.
- **Contêineres na rede `payin-corp`:** chegam aos endereços corporativos pela borda e montam
  `~/.payin/ca/rootCA.pem` (em `/etc/payin/ca.pem`).
- **Limpeza de `~/.payin/purged/`:** é manual.

## Cluster local

Cluster kind `payin` (1 control-plane e 2 workers) ligado ao plano corporativo, com Argo CD lendo o
repositório `gitops` do GitLab ([spec 004](specs/004-cluster-gitops/spec.md)). Depois do plano
corporativo pronto (`task tofu:apply` feito):

```bash
task cluster:up          # cria ou religa o cluster e espera o Argo CD sincronizar tudo
task github:mirror       # uma vez por espelho: deploy key do payin-gitops (usa o gh)
```

Daqui em diante, `task up` sobe os dois planos e `task down` para os dois.

| Endereço | O que é |
|---|---|
| `https://argocd.localtest.me` | Argo CD; "Log in via Keycloak" (`platform-admins` administra, os demais só leem) |
| `127.0.0.1:6443` | API do cluster (contexto `kind-payin`) |
| `127.0.0.1:8443` | Borda do cluster (Envoy Gateway), atrás do repasse por SNI do Traefik |

| Comando | O que faz |
|---|---|
| `task cluster:up` | Pré-voo, cria ou religa o cluster, liga as redes, aplica o `tofu/cluster`, instala o Argo CD na primeira vez e espera as aplicações e a borda |
| `task cluster:stop` | Para os nós; o cluster continua |
| `task cluster:recreate` | Apaga e recria o cluster a partir do `gitops`, depois de você digitar `payin-cluster`; o plano corporativo não é tocado |
| `task github:mirror` | Registra a chave do push mirror como deploy key com escrita no `payin-gitops` e remove chaves de espelhos anteriores |

### Onde está o gitops

- **Fonte:** projeto `payin/platform/gitops` do GitLab. Mudanças entram por MR; o Argo CD verifica a
  cada 60 s.
- **Cópia durável:** [`payin-gitops`](https://github.com/diogenesjcs/payin-gitops) no GitHub,
  atualizado pelo push mirror a cada push na `main`.
- **Depois de um `task down:purge`:** o `task tofu:apply` recria o projeto importando do
  `payin-gitops`; rode `task github:mirror` de novo, porque o espelho novo tem outra chave.
- **Neste repositório:** só o que o Argo CD não pode gerir: `cluster/kind.yaml`,
  `cluster/coredns.yaml` e `cluster/argocd-bootstrap.yaml` (o primeiro Argo CD).

### O que o cluster recebe do plano corporativo

- **Rede:** o Traefik (alias `payin-edge`), o OpenBao e o Mailpit (alias `payin-mail`) entram na rede
  Docker `kind`; o CoreDNS manda
  `gitlab`, `registry`, `sso`, `vault` e `mail.localtest.me` para o Traefik.
- **CA local:** confiada pelos nós; `ConfigMap`s `payin-ca` criados pelo `cluster:up`; a chave fica em
  `kv/platform/ca` para o `ClusterIssuer` do cert-manager (risco aceito só aqui).
- **Segredos:** External Secrets autentica no OpenBao pelo auth Kubernetes; um `ClusterSecretStore`
  por ambiente (`openbao-platform`, `openbao-dev`, `openbao-hml`), cada um só para os seus namespaces.
- **Ambientes:** `payin-dev` e `payin-hml` com cota, `LimitRange` e NetworkPolicies (nada entra nem
  sai, exceto DNS, o próprio namespace, o Gateway e o envio de telemetria ao coletor).
- **Runner:** runner da instância com executor Kubernetes; jobs viram pods em `gitlab-runner`.

## Dados da plataforma

Cada ambiente (`payin-dev`, `payin-hml`) tem PostgreSQL, Kafka, Apicurio Registry e Valkey, declarados no
`gitops` em `data/payin-<amb>/` e geridos por operadores ([spec 005](specs/005-platform-data/spec.md)).
Todas as senhas nascem no OpenTofu (`tofu/openbao/data.tf`), ficam em `kv/<amb>/...` e chegam ao
namespace pelo External Secrets.

| Peça | Endereço no ambiente | Credencial (`Secret`) |
|---|---|---|
| PostgreSQL (1 primário + 1 réplica) | `pg-pooler-rw:5432` para serviços; `pg-rw` direto | `db-<serviço>` (`username`, `password`) |
| Kafka KRaft (dev 1 nó, hml 3) | `kafka-kafka-bootstrap:9092`, SCRAM-SHA-512 | `kafka-<usuário>` (`password`) |
| Apicurio Registry | `http://registry-app-service:8080/apis/registry/v3`; fora do cluster `https://schemas.<amb>.localtest.me` | leitura anônima; escrita com token do Keycloak |
| Valkey | `valkey:6379`, usuário `default` | `valkey-users` (`default`) |

No navegador, `https://schemas.dev.localtest.me` e `https://schemas.hml.localtest.me` pedem login no
Keycloak: `platform-admins` administra (inclusive as regras globais), `payin-devs` publica schemas,
`payin-oncall` só lê. A regra global `COMPATIBILITY=BACKWARD` é criada pelo `Job`
`registry-global-rules` de cada ambiente.

| Comando | O que faz |
|---|---|
| `task data:probe ENV=dev` | Prova ponta a ponta no ambiente: schema no registry, Avro produzido e consumido, banco pelo pooler, Valkey |
| `task data:rotate CAMINHO=dev/prova/db` | Troca uma senha no cofre; o External Secrets entrega em até 1 min e o operador atualiza a role |

### Declarar um banco, um tópico ou um usuário

1. **Senha:** acrescente o caminho em `local.data_secrets` (`tofu/openbao/data.tf`) e rode
   `task tofu:apply`.
2. **Banco:** no `gitops`, um `ExternalSecret` `db-<serviço>` (tipo `kubernetes.io/basic-auth`), a role em
   `Cluster.spec.managed.roles` e um `Database` com `owner` igual à role e `CONNECT` revogado de
   `public` (ver `data/payin-<amb>/postgres.yaml`).
3. **Tópico:** um `KafkaTopic` com rótulo `strimzi.io/cluster: kafka` e nome
   `payin.<domínio>.<evento>.v<N>`.
4. **Usuário Kafka:** um `ExternalSecret` `kafka-<usuário>` e um `KafkaUser` SCRAM com
   `password.valueFrom.secretKeyRef` e ACLs por prefixo (ver `data/payin-<amb>/kafka.yaml`).
5. MR no `gitops`; o Argo CD aplica em até 1 min.

Os dados de teste moram nos volumes do kind e somem num `task cluster:recreate`; bancos, tópicos,
usuários e a regra global voltam do Git, e a prova recria o schema.

## Telemetria

SigNoz com ClickHouse e OTel Collector em dois níveis, no namespace `observability`
([spec 006](specs/006-platform-telemetry/spec.md)). A interface fica em `https://signoz.localtest.me`, com
login no Keycloak feito pelo Envoy Gateway: entra quem está em `payin-devs`, `payin-oncall` ou
`platform-admins`.

| Sinal | Como enviar |
|---|---|
| Logs | JSON na saída padrão, com `level`, `trace_id` e `span_id`; o coletor de nó recolhe |
| Traces e métricas | OTLP para `otel-gateway.observability.svc.cluster.local`, `4317` (gRPC) ou `4318` (HTTP) |

O coletor acrescenta `k8s.*`, `deployment.environment.name` e, se faltar, `service.name`. Traces com erro ou
acima de 1 s ficam todos; dos demais ficam 20%. A métrica `payin.spans.calls` conta todos, porque sai
antes da amostragem. Retenção: 3 dias para logs e traces, 7 para métricas.

| Comando | O que faz |
|---|---|
| `task telemetry:probe ENV=dev` | Prova logs, traces, amostragem e redação no ambiente (cerca de 20 s) |
| `task telemetry:alert-test` | Provoca um alerta e espera o e-mail no Mailpit (até 5 min; costuma levar de 3 a 4) |

- **Todos são administradores no SigNoz:** o login está no Gateway, e o SigNoz roda sem autenticação
  própria. Isso é aceitável só aqui.
- **A redação é uma defesa adicional:** o coletor troca por `****` cartões, CPF e CNPJ com pontuação, JWT,
  `Bearer` e valores de chaves como `password` e `token`. CPF e CNPJ sem pontuação só saem quando a chave
  indica documento. O serviço continua obrigado a não registrar esses dados.
- **Painéis e regras vêm do `gitops`** (`telemetry/config/`). Uma edição manual num objeto `payin` é desfeita
  em até 15 minutos; objetos com outro nome não são tocados.

## Golden path

Um serviço novo usa só peças prontas ([spec 007](specs/007-golden-path-platform/spec.md),
[spec 008](specs/008-golden-path-service/spec.md)):

| Peça | Projeto no GitLab | O que dá |
|---|---|---|
| Pipeline | `platform/ci-templates` | `spec-check`, lint, testes, scans, imagem, versão, deploy em dev, smoke e MR para hml |
| Chart | `platform/charts` | `service-base`: deployment, rota, JWT na borda, telemetria |
| Preset | `platform/speckit-payin` | `payin-base` para o Spec Kit |
| Biblioteca | `libs/kotlin-commons` | `Money`, segurança, log, telemetria e plugin Gradle |

```bash
task service:new NAME=exemplo TEAM=plataforma   # projeto, esqueleto, Spec Kit e pastas do gitops
```

1. Aceite o MR do `gitops` e depois o do esqueleto. O pipeline da `main` leva a dev sozinho.
2. Aceite o MR `chore(hml): promove ...` no `gitops` para ir a hml, com o mesmo digest.
3. Faça commit da linha nova em `config/projects.yaml`.
4. Primeira feature: `/speckit-specify` no clone em `~/src/<nome>`.

| Comando | O que faz |
|---|---|
| `task golden:check` | Prova runners, registry, chart, templates e preset |
| `task golden:hello ENV=dev` | Chama o `hello-kotlin` com token real e acha o trace e o log no SigNoz |
| `task service:preset DIR=...` | Instala ou atualiza o Spec Kit e o preset num repositório |

As versões em uso ficam em [`scripts/lib/golden.sh`](scripts/lib/golden.sh).

**Atenção:** projeto sem espelho no GitHub só existe no GitLab local. O `down:purge` avisa quais se perderiam.

## Solução de problemas

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| `limite da API do GitHub atingido` no `task tools` | Muitas instalações sem token | `gh auth login` e repetir; ou exportar `GITHUB_TOKEN` antes |
| ✘ em uma ferramenta, com dois caminhos | Shell sem o mise ativo, ou outra cópia antes no `PATH` | `exec bash`; remover a outra cópia |
| ✘ `interop do Windows` | Interop do WSL desligado | Ligar `[interop] enabled=true` em `/etc/wsl.conf` e `wsl --shutdown` |
| ✘ em uma porta | Outro programa escutando nela | Parar o programa indicado pelo PID |
| ✘ `docker` | Docker Desktop parado ou sem integração | Abrir o Docker Desktop; *Settings → Resources → WSL integration* |
| ✘ `memória total` | `.wslconfig` ausente ou menor | Ajustar o `.wslconfig` e `wsl --shutdown` |
| `task up:corp`: ✘ `porta 80` ou `443` | Outro programa escutando | Parar o programa indicado pelo PID |
| `task up:corp`: serviços não ficaram saudáveis | Contêiner com erro | `docker compose logs <serviço>`; depois `task down` |
| Aviso de certificado no navegador do Windows | CA não confiada no Windows | `task ca:trust-windows` e aceitar a confirmação |
| `task up:corp`: ✘ OpenBao fechado e sem chave | `~/.payin/secrets/openbao-unseal-key` perdido | Sem a chave, o cofre não abre: `task down:purge` e começar de novo |
| `task vault:init` recusa com "cofre novo, mas já existe chave" | Volume do OpenBao apagado à mão | Mover os arquivos `openbao-*` de `~/.payin/secrets/` ou usar `task down:purge` |
| `task tofu:apply`: "decryption failed" | `tofu-state-passphrase` diferente da usada antes | Restaurar a frase; sem ela, o estado está perdido (`task down:purge`) |
| GitLab responde 502 logo depois de subir | Puma ainda aquecendo | Esperar alguns segundos |
| `task cluster:up`: ✘ `porta 8443` ou `6443` | Outro programa escutando | Parar o programa indicado pelo PID |
| `task cluster:up`: ✘ `kv/...` ausente ou `gitops` sem `bootstrap/root.yaml` | `task tofu:apply` não rodou, ou o import do `gitops` ainda não terminou | `task tofu:apply` e repetir |
| `task cluster:up`: aplicações fora de Synced/Healthy | Chart ou recurso com erro | `kubectl --context kind-payin -n argocd get applications` e a interface do Argo CD |
| `kind create` falha com "cgroup v1" ou pods de ambientes se alcançam | WSL antigo (kernel 5.15) | `wsl --update`, reiniciar o Docker Desktop e `task cluster:recreate` |
| Traefik `unhealthy` com o healthcheck estourando o tempo | Limite de memória baixo sob cgroup v2 | O `compose.yaml` já dá 256 MiB; conferir se não foi reduzido |
| `task data:probe`: ✘ no token ou no registry | Keycloak fora do ar ou registry ainda subindo | `kubectl --context kind-payin -n payin-<amb> get pods`; repetir depois de `registry-app` pronto |
| `task data:probe`: ✘ banco depois de `data:rotate` | `Secret` ainda não atualizado (refresh de 1 min) | Esperar 1 min e repetir |
| `https://signoz.localtest.me` responde 403 | Usuário sem um dos três grupos | Conferir os grupos no Keycloak, sair em `/oauth2/logout` e entrar de novo |
| `task telemetry:probe`: ✘ `log` ou `trace com erro` | Coletor ou SigNoz ainda subindo | `kubectl --context kind-payin -n observability get pods`; repetir |
| `telemetry-config` *Degraded* no Argo CD | Painel sem dados depois de 5 min | `kubectl --context kind-payin -n observability logs job/telemetry-config` |
| Pod em `ImagePullBackOff` com "connection refused" em `gitlab.localtest.me` | Nó sem os nomes da borda | `task cluster:up` religa a rede; `task golden:check` confirma |
| Gradle: "PKIX path building failed" | JDK novo, ainda sem a CA local | `task ca:init` |
| Espelho do `gitops` com erro de autenticação | Deploy key ausente ou de um espelho anterior | `task github:mirror` |
| `tofu:apply` recusa o gitlab: "GitHub não respondeu" | Sem rede: sem saber se o `payin-gitops` existe, nada é aplicado | Repetir com rede |
| `tofu:apply` do gitlab mostra "+ segundo passe" | Instância nova: o provider não envia `signup_enabled=false` ao criar as configurações | Nada; o segundo passe corrige e o apply seguinte dá "No changes" |

## Como o trabalho é feito

Cada bloco do roadmap é uma feature do [GitHub Spec Kit](https://github.github.com/spec-kit/) em `specs/NNN-*`. Os princípios estão na [constituição](.specify/memory/constitution.md), e o índice do comportamento vigente em [`specs/README.md`](specs/README.md).

## Segredos

Nenhum segredo vai para o Git. Os valores locais ficam em `~/.payin/secrets/` e as variáveis esperadas estão em [`.env.example`](.env.example).
