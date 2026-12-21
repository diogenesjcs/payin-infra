# Data Model: Estação de trabalho pronta com um comando

Não há banco de dados. As "entidades" são registros de configuração e de saída.

## Ferramenta fixada

| Campo | Origem | Regra |
|---|---|---|
| chave | `mise.toml`, seção `[tools]` | Nome do registro do mise ou backend explícito (`pipx:…`) |
| versão | `mise.toml` | Exata; proibido `latest`, faixa ou vazio (SC-005) |
| binário | mapeamento no `doctor.sh` | Comando que o shell resolve (ex.: `opentofu` → `tofu`, `openbao` → `bao`, `github-cli` → `gh`) |
| versão em execução | `mise ls --current --json` e, para SDD, `--version` | MUST ser igual à versão fixada |

O mise em si é uma ferramenta fixada fora do `mise.toml`: a versão fica em `MISE_VERSION`, no
`scripts/bootstrap.sh`.

## Item de diagnóstico

| Campo | Valores |
|---|---|
| grupo | `versões`, `memória`, `portas`, `docker`, `config` |
| nome | Ex.: `kubectl`, `porta 443 (windows)`, `memória total` |
| resultado | ✔ ou ✘ |
| encontrado | Valor medido |
| esperado | Valor exigido (mostrado só no ✘) |

Ciclo de vida: todos os itens são calculados em toda execução; o código de saída é 0 só se nenhum
item tiver ✘.

## Porta reservada

| Porta | Finalidade (convenções §1) |
|---|---|
| 80 | HTTP da borda do host |
| 443 | HTTPS da borda do host |
| 2222 | SSH do GitLab |
| 6443 | API do Kubernetes (kind) |
| 8443 | Gateway do kind, atrás do Traefik |

Verificada em dois lados: `windows` e `distro`.
