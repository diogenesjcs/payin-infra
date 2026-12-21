# Data Model: Borda HTTPS do plano corporativo

**Feature**: [spec.md](spec.md) · **Plano**: [plan.md](plan.md)

Sem banco de dados. As "entidades" são arquivos na estação e configuração versionada.

## Segredo do bootstrap

| Campo | Onde | Regra |
|---|---|---|
| nome | `config/secrets.list` (versionado) | minúsculas, dígitos e hífen; único |
| valor | `~/.payin/secrets/<nome>` (estação) | 40 caracteres alfanuméricos; arquivo 600; nunca sobrescrito |

Ciclo de vida: ausente → criado por `task secrets:init` → lido pelos serviços das etapas seguintes.
Não há rotação nesta feature; trocar um valor é apagar o arquivo à mão e rodar de novo, com o
serviço correspondente recriado.

## CA local

| Campo | Onde | Regra |
|---|---|---|
| raiz | `~/.payin/ca/rootCA.pem` | criada uma vez; montada em `/etc/payin/ca.pem` nos contêineres |
| chave | `~/.payin/ca/rootCA-key.pem` | 600; nunca sai da estação |
| confiança na distro | repositório do sistema | instalada por `task ca:init` |
| confiança no Windows | *Raízes confiáveis* do usuário atual | `task ca:trust-windows` / `task ca:untrust-windows` |

## Certificado da borda

| Campo | Onde | Regra |
|---|---|---|
| nomes | — | `*.localtest.me`, `localtest.me` |
| certificado e chave | `~/.payin/ca/edge/cert.pem`, `key.pem` | emitidos pela CA local; chave 600 |
| validade | — | reemitido quando falta, emissor diverge ou vence em < 30 dias |

## Rota da borda

| Campo | Valores |
|---|---|
| host | um endereço `*.localtest.me` |
| modo | `terminado` (TLS na borda) ou `repassado` (SNI, sem abrir TLS) |
| destino | serviço do compose, `api@internal`, nenhum (404 da borda) ou `host.docker.internal:8443` |

Regra de classificação: host da lista corporativa → `terminado`, com destino ou 404; qualquer
outro `*.localtest.me` → `repassado` para `host.docker.internal:8443`.

| Host | Modo | Destino nesta feature |
|---|---|---|
| `mail.localtest.me` | terminado | Mailpit `:8025` |
| `edge.localtest.me` | terminado | painel (`api@internal`) |
| `gitlab`, `registry`, `sso`, `vault`, `sonar`, `pact` | terminado | nenhum (404) até a etapa de cada um |
| qualquer outro | repassado | `host.docker.internal:8443` |
