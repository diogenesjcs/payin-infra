# Contrato: alvos `task` da feature 002

Todos rodam dentro da distro, em `~/src/payin-infra`. Saída no padrão da 001 (`scripts/lib/output.sh`):
uma linha por passo, ✔ ou ✘, sem valores de segredo.

| Alvo | Efeito | Idempotência | Código de saída |
|---|---|---|---|
| `task secrets:init` | Cria `~/.payin/secrets/` (700) e cada nome de `config/secrets.list` (600, aleatório) | Nunca sobrescreve; corrige permissões com aviso | 0; ≠0 se algum segredo existente estiver vazio |
| `task ca:init` | Cria a CA em `~/.payin/ca/` e confia nela na distro (usa `sudo`) | Não recria a CA; reinstala a confiança se faltar | 0; ≠0 se o mkcert falhar |
| `task ca:trust-windows` | Adiciona a raiz às *Raízes confiáveis* do usuário atual no Windows; o Windows pede confirmação | Não faz nada se a raiz já estiver lá | 0; ≠0 se a pessoa recusar ou o interop faltar |
| `task ca:untrust-windows` | Remove a raiz do repositório do usuário no Windows | Não faz nada se a raiz não estiver lá | 0 |
| `task up:corp` | Pré-voo, certificado da borda, `docker compose up -d --wait` | Não recria contêineres sem mudança de configuração | 0 só com tudo saudável; ≠0 no pré-voo (antes de subir) ou se o `--wait` estourar |
| `task down` | `docker compose down --remove-orphans`, preservando volumes | Sem efeito se nada estiver no ar | 0 |

## Mensagens do pré-voo do `up:corp`

| Condição | Mensagem (resumo) |
|---|---|
| Segredo ausente ou vazio | `✘ segredo <nome> ausente — rode task secrets:init` |
| CA ausente | `✘ CA local ausente — rode task ca:init` |
| Porta ocupada por outro processo | `✘ porta <n> ocupada (<windows\|distro>)` |

## Interfaces de rede expostas

| Endereço | Origem |
|---|---|
| `127.0.0.1:80`, `127.0.0.1:443` no host | Traefik |
| `https://mail.localtest.me` | Mailpit (interface) |
| `https://edge.localtest.me` | Painel da borda |
| `mailpit:1025` na rede `payin-corp` | SMTP para os contêineres do plano, sem porta no host |
| Aliases dos hosts corporativos na rede `payin-corp` | Traefik, para os contêineres do plano |
