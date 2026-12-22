# Data Model: Ferramentas corporativas configuradas por código

**Feature**: [spec.md](spec.md) · **Plano**: [plan.md](plan.md)

As entidades são arquivos na estação, configuração versionada e objetos criados por OpenTofu nas
ferramentas.

## Serviço corporativo

| Serviço | Endereço | Volume(s) | Segredos lidos (uid, modo) | `mem_limit` |
|---|---|---|---|---|
| `gitlab` | `gitlab.localtest.me`, `registry.localtest.me`, `127.0.0.1:2222` | `gitlab-config`, `gitlab-logs`, `gitlab-data` | `gitlab-root-password`, `oidc-gitlab-client-secret` (root, padrão) | 4 GB |
| `keycloak` | `sso.localtest.me` | — | `keycloak-admin-password`, `keycloak-db-password` (1000, 0400) | 1 GB |
| `keycloak-db` | só na rede | `keycloak-db-data` | `keycloak-db-password` (999, 0400) | 256 MB |
| `openbao` | `vault.localtest.me` | `openbao-data` | — | 256 MB |

Ciclo de vida: criado pelo `task up:corp`; parado pelo `task down` (volumes ficam); apagado com os
volumes só pelo `task down:purge` com confirmação.

## Segredo gerado

| Campo | Onde | Regra |
|---|---|---|
| nome | `config/secrets.list` | os 4 da 002 + os 8 do [R2](research.md#r2-segredos-novos) |
| valor | `~/.payin/secrets/<nome>` | 40 alfanuméricos, 600, nunca sobrescrito (002) |

Os segredos dos clients são a fonte do valor gravado no Keycloak e em `kv/platform/<client>/`.

## Segredo produzido

| Nome | Produzido por | Validade | Descartado por |
|---|---|---|---|
| `openbao-unseal-key` | `task vault:init` | vida do volume `openbao-data` | `task down:purge` (movido) |
| `openbao-root-token` | `task vault:init` | vida do volume | `task down:purge` (movido) |
| `gitlab-admin-token` | `task gitlab:token` | 90 dias; renovado com < 30 dias | `task down:purge` (movido); revogado na renovação |

Estados do OpenBao: não inicializado → (`vault:init`) inicializado e aberto → (`down`/`up`) fechado →
(`up:corp`, automático) aberto.

## Usuário de teste

Fonte: `config/corp-users.yaml` (versionado, sem senha).

| Nome | E-mail | Grupos | Administrador no GitLab |
|---|---|---|---|
| `teste-dev` | `teste-dev@payin.test` | `payin-devs` | não |
| `teste-oncall` | `teste-oncall@payin.test` | `payin-devs`, `payin-oncall` | não |
| `teste-admin` | `teste-admin@payin.test` | `platform-admins` | sim (pré-criado, R5) |

Senha: `~/.payin/secrets/keycloak-<nome>-password`. O domínio `payin.test` é reservado (RFC 2606), e
os e-mails do GitLab vão para o Mailpit.

## Módulo OpenTofu

| Módulo | Ordem | Estado | Cria |
|---|---|---|---|
| `tofu/keycloak` | 1 | `~/.payin/tofu/keycloak/terraform.tfstate` | [R11](research.md#r11-keycloak-por-opentofu) |
| `tofu/openbao` | 2 | `~/.payin/tofu/openbao/terraform.tfstate` | [R12](research.md#r12-openbao-por-opentofu) |
| `tofu/gitlab` | 3 | `~/.payin/tofu/gitlab/terraform.tfstate` | [R10](research.md#r10-configuração-do-gitlab-por-opentofu), R5 |

Regras: estado e plano criptografados (`enforced`); pasta `~/.payin/tofu/` 700; nenhum módulo lê o
estado de outro.

## Objetos nas ferramentas

| Ferramenta | Objeto | Quantidade |
|---|---|---|
| Keycloak | realms `corp` e `payin`; grupos; usuários; clients; escopo `groups`; scopes da API | 2, 3, 3, 5, 1, 3 |
| GitLab | grupo `payin` + subgrupos; projetos de `platform/`; proteções da `main`; administradores pré-criados; configurações da instância | 1 + 5, 4, 4, 1, 1 |
| OpenBao | montagens `kv` e `transit`; auth `oidc` e `kubernetes`; políticas; grupos externos; segredos `kv/platform/*` | 2, 2, 3, 3, 5 |
