# payin-infra

Infraestrutura como código de um laboratório de pagamentos *pay-in* que roda numa única máquina, com fidelidade corporativa: estação de trabalho, plano corporativo (GitLab, Keycloak, OpenBao) e Kubernetes local.

As decisões de arquitetura, o roadmap e as convenções ficam em [payin-architecture](https://github.com/diogenesjcs/payin-architecture).

## Estado

| Fase | Conteúdo | Estado |
|---|---|---|
| F0 | Estação de trabalho: ferramentas fixadas, `task tools`, `task doctor` | concluída |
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
| `https://mail.localtest.me` | Mailpit; recebe os e-mails do GitLab |
| `https://edge.localtest.me` | Painel da borda, somente leitura |
| Outro `*.localtest.me` | Repassado por SNI ao gateway do cluster em `127.0.0.1:8443` |

| Comando | O que faz |
|---|---|
| `task down` | Para o plano; os volumes continuam |
| `task tofu:plan` | Mostra o que o `tofu:apply` mudaria, sem aplicar |
| `task gitlab:token` | Recria o token de administração do GitLab (o `tofu:apply` já faz quando falta ou está perto de vencer) |
| `task down:purge` | Apaga os volumes do plano, depois de você digitar `payin-corp`. Move o estado do OpenTofu e os segredos produzidos para `~/.payin/purged/<data-hora>/` |
| `task ca:untrust-windows` | Remove a CA das raízes confiáveis do Windows |

### Login de teste

| Usuário | Grupos | Senha |
|---|---|---|
| `teste-dev` | `payin-devs` | `~/.payin/secrets/keycloak-teste-dev-password` |
| `teste-oncall` | `payin-devs`, `payin-oncall` | `~/.payin/secrets/keycloak-teste-oncall-password` |
| `teste-admin` | `platform-admins` (administrador do GitLab) | `~/.payin/secrets/keycloak-teste-admin-password` |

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
| `tofu:apply` do gitlab mostra "+ segundo passe" | Instância nova: o provider não envia `signup_enabled=false` ao criar as configurações | Nada; o segundo passe corrige e o apply seguinte dá "No changes" |

## Como o trabalho é feito

Cada bloco do roadmap é uma feature do [GitHub Spec Kit](https://github.github.com/spec-kit/) em `specs/NNN-*`. Os princípios estão na [constituição](.specify/memory/constitution.md), e o índice do comportamento vigente em [`specs/README.md`](specs/README.md).

## Segredos

Nenhum segredo vai para o Git. Os valores locais ficam em `~/.payin/secrets/` e as variáveis esperadas estão em [`.env.example`](.env.example).
