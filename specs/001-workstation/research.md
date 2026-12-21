# Research: Estação de trabalho pronta com um comando

**Feature**: [spec.md](spec.md) · **Plano**: [plan.md](plan.md) · **Data**: 2026-12-21

Cada item resolve uma dúvida do contexto técnico. Nenhum introduz ferramenta fora das ADRs.

## R1. Versões fixadas

**Decisão:** estáveis mais recentes em 2026-12-21, consultadas com `mise latest` e `mise ls-remote`
(ADR-0036, regra 1).

| Ferramenta | Chave no `mise.toml` | Versão | Origem da decisão |
|---|---|---|---|
| mise | (bootstrap, `MISE_VERSION`) | 2026.12.14 | ADR-0036 |
| task | `task` | 3.55.0 | ADR-0028 |
| kind | `kind` | 0.33.0 | ADR-0004 |
| kubectl | `kubectl` | 1.38.0 | ADR-0004 |
| helm | `helm` | 4.3.3 | ADR-0008 |
| k9s | `k9s` | 0.60.0 | roadmap F0 |
| OpenTofu | `opentofu` | 1.13.12 | ADR-0028 |
| mkcert | `mkcert` | 1.4.4 | ADR-0010 |
| JDK 25 | `java` | temurin-25.0.5.1+2.0.LTS | ADR-0020, ADR-0038 |
| Go | `go` | 1.27.5 | ADR-0022 |
| Gradle | `gradle` | 9.9.4 | ADR-0020 |
| k6 | `k6` | 2.4.0 | ADR-0025 |
| cliente do OpenBao | `openbao` | 2.7.4 | ADR-0013 |
| cliente do GitHub | `github-cli` | 2.108.0 | ADR-0035 |
| cliente do GitLab | `glab` | 1.140.0 | ADR-0005 |
| uv | `uv` | 0.14.0 | ADR-0034 (pré-requisito do Spec Kit) |
| Spec Kit | `"pipx:git+https://github.com/github/spec-kit.git"` | v1.5.1 | ADR-0034 |
| Claude Code | `claude` | 2.1.353 | ADR-0034 |
| jq | `jq` | versão estável na implementação | auxiliar dos scripts (ver R5) |

**Alternativas rejeitadas:** `latest` ou faixas (`1.38`): violam a ADR-0036 e o princípio IV.

## R2. Bootstrap do mise e do task

**Problema:** `task tools` precisa do `task`, que vem do mise, que ainda não existe numa distro
limpa.

**Decisão:** um script `scripts/bootstrap.sh`, idempotente e sem `sudo`:

1. Se `mise` faltar ou tiver versão diferente da fixada, instala com o instalador oficial e
   `MISE_VERSION` fixado no próprio script.
2. Marca o repositório como confiável (`mise trust`) e roda `mise install`.
3. Garante `eval "$(mise activate bash)"` no `~/.bashrc`, uma única vez.
4. Aplica as configurações de ferramentas (R4).

Se `gh auth token` devolver um token, o script o exporta como `GITHUB_TOKEN` só para o processo
do `mise install` (FR-015). O token não vai para arquivo nem para a saída.

`task tools` apenas chama esse script. O README manda rodar o script na primeira vez e
`task tools` depois.

**Alternativas rejeitadas:** instalar `task` por `apt` (versão fora do código); exigir
`mise` instalado à mão (passo manual a mais, viola o princípio II).

## R3. Spec Kit e Claude Code pelo mise

**Decisão:**
- Spec Kit pelo backend `pipx` do mise, a partir da tag `v1.5.1` do Git. Com `uv` no
  `mise.toml`, o mise usa `uv tool` por baixo, como no processo SDD.
- Claude Code pelo registro `claude` do mise (backend `aqua`, binário oficial, sem Node).

**Migração desta estação:** a F0.2 instalou os dois à mão (`uv tool install` e instalador nativo).
Uma tarefa única remove essas cópias para que o `PATH` resolva as do mise; o `task doctor` detecta
se alguma sobrar.

**Alternativas rejeitadas:** pacote npm do Claude Code (exigiria Node só para isso).

## R4. Atualização automática do Claude Code desligada

**Decisão:** o bootstrap grava `"env": {"DISABLE_AUTOUPDATER": "1"}` em `~/.claude/settings.json`,
mesclando com o conteúdo existente via `jq` (idempotente). Vale para qualquer sessão, dentro ou
fora do repositório.

**Alternativas rejeitadas:** variável só no `[env]` do `mise.toml` (vale apenas dentro do
diretório do repositório; uma sessão aberta fora dele se atualizaria).

## R5. Como o `task doctor` confere "a versão efetivamente executada"

**Decisão:** para cada ferramenta do `mise.toml`, dois testes:

1. `mise ls --current --json` mostra a versão fixada como instalada e ativa.
2. O binário que o shell resolve (`command -v <bin>`) é o mesmo que `mise which <bin>` aponta.

Se outro binário vier antes no `PATH` (por exemplo, um `kubectl` do sistema ou o Claude Code
instalado à mão), o teste 2 falha e mostra os dois caminhos. Para o Claude Code e o Spec Kit, o
doctor também compara a saída de `--version` / `specify version` com a versão fixada.

`jq` entra no `mise.toml` porque os scripts leem JSON do mise e de `settings.json`.

**Alternativas rejeitadas:** uma expressão regular por ferramenta sobre `--version` (frágil, cada
ferramenta formata diferente).

## R6. Portas no Windows e na distro

**Decisão:**
- Distro: `ss -ltnH` e busca da porta em qualquer endereço local.
- Windows: `netstat.exe -ano -p TCP` pelo interop do WSL, linhas `LISTENING` na porta.
- Ocupada em qualquer um dos lados → ✘ com o lado e o processo (PID no Windows).

Portas: 80, 443, 2222, 6443, 8443 (convenções §1). A lista fica numa variável do Taskfile, com
comentário apontando para as convenções.

## R7. Memória, Docker e saída

- **Memória:** `MemTotal` de `/proc/meminfo`, convertido para GiB, ≥ 23.
- **Docker:** `docker info --format '{{.ServerVersion}}'` com limite de 10 s. Falha de permissão
  ou daemon parado → ✘ com a mensagem do Docker.
- **Saída:** uma linha por item (`✔ nome  valor` ou `✘ nome  encontrado=… esperado=…`), um resumo
  final e código 1 se algum item falhar. Todos os itens rodam mesmo após falha.
- **Somente leitura:** o doctor não chama `mise install`, não grava arquivos e não para processos.

## R8. Como testar as falhas sem quebrar a estação

**Decisão:** o doctor aceita variáveis de ambiente que só mudam o **esperado**, sem tocar na
máquina:

| Variável | Efeito |
|---|---|
| `DOCTOR_MIN_MEM_GB` | Exige mais memória (ex.: 999 força ✘); valores abaixo de 23 são ignorados (FR-017) |
| `DOCTOR_EXTRA_PORTS` | Acrescenta portas à verificação (ex.: uma porta aberta de propósito) |
| `DOCKER_HOST` | Aponta para um socket inexistente e simula Docker fora do ar |

A versão divergente é provocada com `mise.local.toml` (fora do Git) fixando outra versão de uma
ferramenta. Os cenários estão no [quickstart](quickstart.md).

**Alternativas rejeitadas:** um framework de testes de shell; não há ADR que o escolha, e os
cenários cabem em comandos do quickstart.

## R9. Teste em distro limpa

**Decisão:** `wsl --import` de uma distro temporária `payin-clean-test` a partir da mesma imagem
oficial usada na F0.1, com aprovação do usuário, seguindo só o README, e `wsl --unregister` no fim.
Não vira alvo do Taskfile (spec, premissas).
