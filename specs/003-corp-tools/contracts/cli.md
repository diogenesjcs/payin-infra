# Contrato: alvos `task` da feature 003

Todos rodam dentro da distro, em `~/src/payin-infra`. Saída no padrão da 001: uma linha por passo,
✔ ou ✘, sem valores de segredo. Os alvos da 002 continuam valendo; abaixo, só o que é novo ou
muda.

| Alvo | Efeito | Idempotência | Código de saída |
|---|---|---|---|
| `task up:corp` (muda) | Pré-voo (+ porta 2222, + 8 segredos), certificado, `compose up --wait` (até 900 s), abertura do OpenBao | Não recria sem mudança; não reabre cofre aberto | 0 com tudo pronto, inclusive com o cofre não inicializado (aviso); ≠0 no pré-voo, no `--wait`, ou com o cofre inicializado e sem chave |
| `task vault:init` | Inicializa o OpenBao, grava chave e token (600), abre o cofre | Já inicializado: não faz nada e diz isso | 0; ≠0 se o plano estiver parado ou se um arquivo existir com o cofre novo |
| `task gitlab:token` | Revoga e recria o token `payin-tofu` do root (90 dias) | Sempre recria; o `tofu:apply` só chama quando precisa | 0; ≠0 se o GitLab não estiver pronto |
| `task tofu:plan` | `tofu plan` dos três módulos, em ordem | Somente leitura | 0; ≠0 em erro |
| `task tofu:apply` | Pré-requisitos, token se preciso, `tofu apply` de keycloak → openbao → gitlab | Segunda execução: "No changes" nos três | 0; ≠0 no primeiro módulo que falhar (os seguintes não rodam) |
| `task down:purge` | Mostra o que apaga; com confirmação, `down -v` e move o estado e os segredos produzidos para `~/.payin/purged/<data-hora>/` | Sem volumes: só move o que existir | 0; ≠0 sem confirmação (nada muda) |

## Confirmação do `down:purge`

```text
interativo:     digitar payin-corp quando pedido
não interativo: CONFIRM=payin-corp task down:purge
```

## Pré-requisitos do `tofu:apply`

| Condição | Mensagem (resumo) |
|---|---|
| Plano parado | `✘ plano corporativo parado — rode task up:corp` |
| OpenBao não inicializado | `✘ OpenBao não inicializado — rode task vault:init` |
| OpenBao fechado | `✘ OpenBao fechado — rode task up:corp` |
| Frase do estado ausente | `✘ segredo tofu-state-passphrase ausente — rode task secrets:init` |

## Interfaces de rede novas

| Endereço | Origem |
|---|---|
| `127.0.0.1:2222` no host | SSH do GitLab |
| `https://gitlab.localtest.me` | GitLab |
| `https://registry.localtest.me` | Container Registry do GitLab |
| `https://sso.localtest.me` | Keycloak (saúde e métricas só em `keycloak:9000` na rede) |
| `https://vault.localtest.me` | OpenBao |
