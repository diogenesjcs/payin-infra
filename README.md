# payin-infra

Infraestrutura como código de um laboratório de pagamentos *pay-in* que roda numa única máquina, com fidelidade corporativa: estação de trabalho, plano corporativo (GitLab, Keycloak, OpenBao) e Kubernetes local.

As decisões de arquitetura, o roadmap e as convenções ficam em [payin-architecture](https://github.com/diogenesjcs/payin-architecture).

## Estado

| Fase | Conteúdo | Estado |
|---|---|---|
| F0 | Estação de trabalho: ferramentas fixadas, `task tools`, `task doctor` | em andamento |
| F1 | Plano corporativo | — |
| F2+ | Cluster, GitOps, dados, observabilidade | — |

## Requisitos

| Item | Valor |
|---|---|
| Sistema | Windows 11 com 32 GB de RAM |
| Docker | Docker Desktop com backend WSL2 e integração ligada para a distro |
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

## Solução de problemas

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| `limite da API do GitHub atingido` no `task tools` | Muitas instalações sem token | `gh auth login` e repetir; ou exportar `GITHUB_TOKEN` antes |
| ✘ em uma ferramenta, com dois caminhos | Shell sem o mise ativo, ou outra cópia antes no `PATH` | `exec bash`; remover a outra cópia |
| ✘ `interop do Windows` | Interop do WSL desligado | Ligar `[interop] enabled=true` em `/etc/wsl.conf` e `wsl --shutdown` |
| ✘ em uma porta | Outro programa escutando nela | Parar o programa indicado pelo PID |
| ✘ `docker` | Docker Desktop parado ou sem integração | Abrir o Docker Desktop; *Settings → Resources → WSL integration* |
| ✘ `memória total` | `.wslconfig` ausente ou menor | Ajustar o `.wslconfig` e `wsl --shutdown` |

## Como o trabalho é feito

Cada etapa do roadmap é uma feature do [GitHub Spec Kit](https://github.github.com/spec-kit/) em `specs/NNN-*`. Os princípios estão na [constituição](.specify/memory/constitution.md), e o índice do comportamento vigente em [`specs/README.md`](specs/README.md).

## Segredos

Nenhum segredo vai para o Git. Os valores locais ficam em `~/.payin/secrets/` e as variáveis esperadas estão em [`.env.example`](.env.example).
