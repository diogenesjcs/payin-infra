# Research: Ferramentas corporativas configuradas por código

**Feature**: [spec.md](spec.md) · **Plano**: [plan.md](plan.md) · **Data**: 2026-12-21

Cada item resolve uma dúvida do contexto técnico. Os itens marcados com *medido* foram testados na
estação em 2026-12-21.

## R1. Como os contêineres leem os segredos de `~/.payin/secrets/`

**Decisão:** segredos do compose com origem `environment`. O `corp.sh` lê cada arquivo para uma
variável `PAYIN_SECRET_<NOME>` só no processo do `docker compose`, e o compose copia o valor para
`/run/secrets/<nome>` dentro do contêiner, com o `uid` e o `mode` declarados no serviço.

*Medido:*

| Forma | Resultado |
|---|---|
| Segredo `file:` (bind mount de arquivo 600 do uid 1001) | Postgres (uid 999) e Keycloak (uid 1000) recebem `Permission denied`; o compose ignora `uid` e `mode` |
| Segredo `environment:` com `uid: "999"`, `mode: 0400` | Arquivo copiado com dono 999 e modo 0400; lido pelo Postgres; **nenhuma** variável aparece no `env` do contêiner |

Consequência: todo `docker compose` que cria contêineres passa pelo `corp.sh`, que exporta as
variáveis. Comandos que não criam contêineres (`ps`, `logs`, `exec`, `down`) funcionam sem elas, e
isso é conferido na implementação (T003).

**Alternativas rejeitadas:** variável de ambiente no contêiner (aparece no `docker inspect`, viola
FR-008); copiar os arquivos com `chown` para cada uid (exige `sudo` a cada subida); deixar os
arquivos 644 (viola as convenções §5).

## R2. Segredos novos

**Decisão:** dois tipos (data-model).

Gerados por `task secrets:init`, acrescentados a `config/secrets.list`:
`keycloak-teste-dev-password`, `keycloak-teste-oncall-password`, `keycloak-teste-admin-password`,
`oidc-gitlab-client-secret`, `oidc-openbao-client-secret`, `oidc-argocd-client-secret`,
`oidc-signoz-client-secret`, `oidc-grafana-client-secret`.

Os segredos dos clients são gerados antes de o Keycloak existir porque o GitLab precisa do seu na
configuração de arranque. O OpenTofu grava o mesmo valor no client do Keycloak e em
`kv/platform/<client>/oidc-client-secret`. Assim nenhum módulo depende da saída de outro, e o
GitLab sobe com a configuração final desde a primeira vez.

Produzidos por ferramenta, sem entrar na lista: `openbao-unseal-key` e `openbao-root-token`
(`task vault:init`), `gitlab-admin-token` (`task gitlab:token`). O pré-voo do `up:corp` exige só os
gerados. Os produzidos têm os próprios comandos.

## R3. GitLab: configuração do Omnibus

**Decisão:** `GITLAB_OMNIBUS_CONFIG` no `compose.yaml`, com os segredos lidos dos arquivos em Ruby
(`File.read('/run/secrets/...').strip`), nunca interpolados. Pontos principais:

| Tema | Configuração |
|---|---|
| Endereços | `external_url 'https://gitlab.localtest.me'`; `registry_external_url 'https://registry.localtest.me'` |
| TLS na borda | `nginx['listen_https'] = false`, porta 80; `registry_nginx['listen_https'] = false`, porta 5050; cabeçalhos `X-Forwarded-Proto https` e `X-Forwarded-Ssl on` |
| Proxy confiável | `gitlab_rails['trusted_proxies']` e `nginx['real_ip_trusted_addresses']` com a faixa da rede `payin-corp` (`172.16.0.0/12`) |
| SSH | `gitlab_rails['gitlab_shell_ssh_port'] = 2222`; porta `127.0.0.1:2222:22` |
| Memória (FR-003) | `puma['worker_processes'] = 0` (modo único); `sidekiq['concurrency'] = 10`; `prometheus_monitoring['enable'] = false`; `gitlab_kas['enable'] = false`; `gitlab_pages['enable'] = false`; `gitlab_rails['usage_ping_enabled'] = false` |
| Root | `gitlab_rails['initial_root_password']` lido de `/run/secrets/gitlab-root-password` (vale só na primeira inicialização do volume) |
| Package Registry | Ligado por padrão no CE; conferido pela API (`packages_enabled`) |

O contêiner do GitLab roda como root no arranque (o `reconfigure` lê os arquivos), então os segredos
dele usam o modo padrão.

**Alternativas rejeitadas:** `gitlab.rb` montado como arquivo (o Omnibus reescreve
`/etc/gitlab`; a variável é o caminho documentado para contêiner); HTTPS dentro do GitLab (a borda
já termina o TLS, ADR-0037).

## R4. GitLab confiando no Keycloak

**Decisão:** a raiz da CA local montada em `/etc/gitlab/trusted-certs/payin-ca.crt`, que o Omnibus
acrescenta ao seu pacote de CAs no `reconfigure`. O GitLab alcança `https://sso.localtest.me` pelo
alias da borda na rede `payin-corp` (002, R7).

## R5. Login OIDC no GitLab CE e administradores

**Decisão:** provedor `openid_connect` no `GITLAB_OMNIBUS_CONFIG`, com:

- `issuer: 'https://sso.localtest.me/realms/corp'`, `discovery: true`, `pkce: true`;
- `uid_field: 'preferred_username'`, escopos `openid profile email`;
- `client_options`: `identifier: 'gitlab'`, segredo lido de `/run/secrets/oidc-gitlab-client-secret`,
  `redirect_uri: 'https://gitlab.localtest.me/users/auth/openid_connect/callback'`;
- `label: 'Keycloak'`;
- `omniauth_allow_single_sign_on: ['openid_connect']` (cria a conta no primeiro login);
  `omniauth_block_auto_created_users: false`; `omniauth_auto_link_user: ['openid_connect']`.

Administradores (FR-015): o "administrador por grupo do OIDC" (`admin_groups`) é Premium. No CE, o
módulo `tofu/gitlab` pré-cria um `gitlab_user` com `is_admin = true` para cada membro de
`platform-admins` (mesmo nome de usuário e e-mail do Keycloak, senha aleatória descartada). No
primeiro login SSO, o `omniauth_auto_link_user` liga a identidade à conta existente pelo e-mail. Tirar
alguém do grupo no código destrói a conta pré-criada no próximo apply. O nome de usuário fica igual,
para nenhuma conta ser duplicada (US3-3).

Senha local (FR-016): o `gitlab_application_settings` liga
`disable_password_authentication_for_users_with_sso_identities` e desliga `signup_enabled`. O login
por senha na web continua ligado só para quem não tem identidade SSO, ou seja, o root.

Fonte: documentação do GitLab sobre OIDC e restrições de login, consultada em 2026-12-21. A
página de OIDC marca "Configure users based on OIDC group membership" como Premium/Ultimate.

**Alternativas rejeitadas:** desligar o login por senha na web para todos (tranca o root fora, e o
acesso de emergência passaria a exigir o console Rails); script que promove o usuário depois do
primeiro login (exige um segundo passo depois da ação da pessoa).

## R6. Keycloak

**Decisão:** `kc.sh start` (modo produção, com build automático no arranque), com:

| Tema | Configuração |
|---|---|
| Banco | `KC_DB=postgres`, `KC_DB_URL=jdbc:postgresql://keycloak-db:5432/keycloak`, usuário `keycloak` |
| Proxy | `KC_HOSTNAME=https://sso.localtest.me`, `KC_HTTP_ENABLED=true`, `KC_PROXY_HEADERS=xforwarded` |
| Saúde e métricas | `KC_HEALTH_ENABLED=true`, `KC_METRICS_ENABLED=true`, na porta de gestão 9000, sem rota na borda |
| Admin | `KC_BOOTSTRAP_ADMIN_USERNAME=admin`; senha lida do arquivo |
| Memória | Limite do contêiner 1 GB; a JVM do Keycloak usa porcentagem da memória do contêiner |

O Keycloak não lê `*_FILE`. O `entrypoint` do serviço é um `bash -c` que exporta `KC_DB_PASSWORD`
e `KC_BOOTSTRAP_ADMIN_PASSWORD` a partir de `/run/secrets/` e faz `exec kc.sh start`. As variáveis
existem só no processo, não na configuração do contêiner (`docker inspect`).

Healthcheck: a imagem não tem `curl` nem `wget` (*medido*); usa o `/dev/tcp` do bash para pedir
`/health/ready` na porta 9000.

O admin do bootstrap é "temporário" para o Keycloak, que mostra um aviso. Localmente ele é o admin
do OpenTofu, e trocá-lo por uma service account permanente fica como evolução.

PostgreSQL: `POSTGRES_PASSWORD_FILE` com o segredo copiado para o uid 999 (R1); volume
`keycloak-db-data`; healthcheck `pg_isready`. A major 18 foi fixada na F1.0.

## R7. OpenBao

**Decisão:** configuração em `openbao/config.hcl`, montada em `/openbao/config/`, e comando
`server` (o entrypoint da imagem passa `-config=/openbao/config`; *medido*).

```hcl
ui            = true
disable_mlock = true            # recomendado com armazenamento integrado
api_addr      = "https://vault.localtest.me"
cluster_addr  = "http://openbao:8201"
storage "raft" { path = "/openbao/file"  node_id = "openbao-1" }
listener "tcp" { address = "0.0.0.0:8200"  tls_disable = true }   # TLS na borda
```

Volume `openbao-data` em `/openbao/file`. Healthcheck com o `wget` da imagem (*medido*) em
`/v1/sys/health?uninitcode=200&sealedcode=200`: o contêiner é "saudável" quando responde, aberto ou
não. Assim o `--wait` não trava na primeira subida, e a abertura é responsabilidade do `corp.sh`.

`task vault:init` (`scripts/vault.sh init`) usa o CLI `bao` do `mise.toml` contra
`https://vault.localtest.me`: `bao operator init -key-shares=1 -key-threshold=1 -format=json`. Grava
a chave e o token com `noclobber`, sem eco, e abre o cofre. Ele recusa se o cofre já estiver
inicializado, ou se algum dos dois arquivos já existir.

Abertura automática: depois do `--wait`, o `corp.sh` consulta `/v1/sys/seal-status`. Se o cofre
estiver inicializado e fechado, roda `bao operator unseal` com a chave lida do arquivo pela entrada
padrão, nunca como argumento.

Uma única parte de chave (`key-shares=1`) é uma concessão local, registrada no README com a chave no
disco (FR-007).

## R8. OpenTofu: estado local criptografado

**Decisão:** cada módulo tem um `backend "local" {}` vazio e um bloco `encryption` com chave `pbkdf2`
a partir de `var.state_passphrase`, método `aes_gcm`, `enforced = true` para estado e plano.
O `scripts/tofu.sh` faz:

1. `tofu init -backend-config=path=$HOME/.payin/tofu/<módulo>/terraform.tfstate`, com a pasta 700;
2. exporta `TF_VAR_state_passphrase` e as credenciais do provider a partir dos arquivos (variáveis
   só do processo);
3. `tofu apply -auto-approve`.

Ordem: `keycloak` → `openbao` → `gitlab`. Nenhum lê o estado de outro (R2). A ordem só garante que o
Keycloak tenha o client `openbao` antes de o OpenBao validar o OIDC.

As variáveis no bloco `encryption` são avaliadas cedo; recurso presente desde o OpenTofu 1.8. A
versão fixada é a 1.13.12. Fonte: documentação de state encryption do OpenTofu, consultada em
2026-12-21.

Credenciais dos providers:

| Módulo | Provider (fixado na F1.0) | Credencial |
|---|---|---|
| keycloak | keycloak/keycloak 5.11.0 | `admin-cli` com o admin do bootstrap, realm `master` |
| openbao | hashicorp/vault 5.14.0 | `VAULT_TOKEN` = token raiz |
| gitlab | gitlabhq/gitlab 19.7.0 | `GITLAB_TOKEN` = token de administração (R9) |

TLS: os providers são Go e usam o repositório do sistema da distro, onde a CA local já está (002).
Nenhuma opção de "inseguro".

Detalhe de `tofu:plan`: existe `task tofu:plan` (somente leitura) para conferir mudanças sem aplicar.
A segunda execução do apply é conferida pela saída "No changes" de cada módulo (SC-003).

## R9. Token de administração do GitLab

**Decisão:** `task gitlab:token` (`scripts/gitlab-token.sh`) roda `gitlab-rails runner` no contêiner
e:

1. revoga os tokens do root chamados `payin-tofu`;
2. cria um novo com escopo `api`, validade de 90 dias e esse nome;
3. imprime o valor na saída padrão, que o script grava direto no arquivo com `umask 077`, sem eco.

O `task tofu:apply` chama o comando quando o arquivo falta, quando `GET /api/v4/personal_access_tokens/self`
não responde 200, ou quando faltam menos de 30 dias para o token vencer. O `gitlab-rails runner`
leva dezenas de segundos, mas roda poucas vezes por ano.

## R10. Configuração do GitLab por OpenTofu

**Decisão:**

- `gitlab_group` `payin` (visibilidade `internal`) e cinco subgrupos;
- `gitlab_project` para os quatro projetos de `platform/`, com `initialize_with_readme = true`, para
  a `main` existir desde o início, `squash_option = "always"`, `merge_method = "merge"`,
  `only_allow_merge_if_pipeline_succeeds = false`;
- `gitlab_branch_protection` na `main`: push `no one`, merge `developer`, sem force push;
- `gitlab_application_settings`: R5;
- `gitlab_user` para os administradores: R5.

Pipeline obrigatório: no 19.7, um projeto sem pipeline ainda pode ter os MRs bloqueados pela regra. A
regra fica desligada e é ligada pelo bloco que traz o pipeline do projeto (spec, Assumptions).

Fonte única de usuários: `config/corp-users.yaml` (nome, e-mail, grupos), lido com `yamldecode` pelos
módulos `keycloak` e `gitlab`. As senhas vêm de `~/.payin/secrets/keycloak-<nome>-password`.

## R11. Keycloak por OpenTofu

**Decisão:**

- realm `corp`: `keycloak_group` × 3; `keycloak_user` × 3 com `initial_password` (`temporary = false`)
  e `keycloak_user_groups`;
- `keycloak_openid_client_scope` `groups` com um mapper de grupos (`full_path = false`, claim
  `groups` no ID token, no access token e no userinfo), atribuído como escopo padrão dos 5 clients;
- `keycloak_openid_client` × 5, confidenciais, `standard_flow_enabled`, com `client_secret` do
  arquivo e os endereços de retorno:

| Client | Endereços de retorno |
|---|---|
| gitlab | `https://gitlab.localtest.me/users/auth/openid_connect/callback` |
| openbao | `https://vault.localtest.me/ui/vault/auth/oidc/oidc/callback`, `http://localhost:8250/oidc/callback` (CLI) |
| argocd | `https://argocd.localtest.me/auth/callback` |
| signoz | `https://signoz.localtest.me/*` |
| grafana | `https://insights.localtest.me/login/generic_oauth` |

- realm `payin`: `keycloak_openid_client_scope` × 3 (`payments:write`, `payments:read`,
  `refunds:write`), com `include_in_token_scope = true`. Os clients de merchants e as service
  accounts vêm com os serviços (F4).

## R12. OpenBao por OpenTofu

**Decisão:**

- `vault_mount` `kv` (tipo `kv-v2`) e `transit`;
- `vault_jwt_auth_backend` `oidc` (tipo `oidc`), com `oidc_discovery_url` do realm `corp`,
  `oidc_discovery_ca_pem` com a raiz da CA local, client `openbao`, papel padrão `default`;
- `vault_jwt_auth_backend_role` `default`: `user_claim = "preferred_username"`,
  `groups_claim = "groups"`, os endereços de retorno do R11, política `default`;
- `vault_identity_group` externo + `vault_identity_group_alias` para cada grupo do Keycloak, com as
  políticas:

| Grupo | Política | Pode |
|---|---|---|
| `platform-admins` | `platform-admin` | Tudo (`path "*"`) |
| `payin-oncall` | `oncall` | Ler `kv/data/dev/*` e `kv/data/hml/*` |
| `payin-devs` | `dev` | Ler `kv/data/dev/*` |

- `vault_auth_backend` `kubernetes`, sem `vault_kubernetes_auth_backend_config` (F1.3);
- `vault_kv_secret_v2` `kv/platform/<client>/oidc-client-secret` para os 5 clients.

O OpenBao alcança `https://sso.localtest.me` pelo alias da borda e confia pela CA informada no
backend.

## R13. Rotas da borda e tempos

**Decisão:** `edge/dynamic/routes.yml` ganha:

| Host | Serviço |
|---|---|
| `gitlab.localtest.me` | `http://gitlab:80` |
| `registry.localtest.me` | `http://gitlab:5050` |
| `sso.localtest.me` | `http://keycloak:8080` |
| `vault.localtest.me` | `http://openbao:8200` |

A lista de hosts corporativos não muda (os quatro já estavam nela desde a 002). O entrypoint
`websecure` ganha `transport.respondingTimeouts.readTimeout: 600s`: o padrão do Traefik (60 s)
corta o envio de camadas grandes ao registry.

## R14. Espera e ordem de subida

**Decisão:** `CORP_WAIT_TIMEOUT` padrão passa de 90 para 900 segundos. O GitLab tem `start_period`
de 600 s no healthcheck (`/opt/gitlab/bin/healthcheck`, da imagem). O Keycloak usa
`depends_on: keycloak-db: condition: service_healthy`. Os outros sobem em paralelo.

## R15. `task down:purge`

**Decisão:** `scripts/corp.sh purge`:

1. Mostra o que será apagado (volumes e caminhos) e exige digitar `payin-corp`, ou
   `CONFIRM=payin-corp` para uso não interativo.
2. Roda `docker compose down -v --remove-orphans`.
3. Move `~/.payin/tofu/`, `openbao-unseal-key`, `openbao-root-token` e `gitlab-admin-token` para
   `~/.payin/purged/<data-hora>/` (700).

Nada é apagado de `~/.payin/` (FR-017). Limpar `~/.payin/purged/` é manual e fica documentado.

## R16. Limites de memória

| Serviço | Esperado em repouso | `mem_limit` |
|---|---|---|
| GitLab | 2,5 a 3,5 GB | 4 GB |
| Keycloak | 500 a 700 MB | 1 GB |
| PostgreSQL do Keycloak | 30 a 60 MB | 256 MB |
| OpenBao | 50 a 100 MB | 256 MB |
| Borda + Mailpit (002) | ~30 MB | 192 MB |

A medição usa o RSS do cgroup (método da 002). A meta da SC-005 é o total abaixo de 5 GB.
