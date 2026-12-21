# Quickstart: validar a feature 001

Comandos para validar cada cenário da [spec](spec.md). Rodar dentro da distro, em
`~/src/payin-infra`.

## Verificação das issues

```bash
# F0.3
task tools
mise ls --current
kind version && kubectl version --client && helm version && tofu version && java -version \
  && go version && k6 version && bao version && glab version && gh --version
specify version && claude --version

# F0.4
task doctor; echo "exit=$?"
```

## História 1: instalar com um comando

| Cenário | Comando | Esperado |
|---|---|---|
| US1-1 instalação | `task tools; echo "exit=$?"` | `exit=0`; `mise ls --current` sem `missing` |
| US1-2 idempotência | `time task tools` duas vezes; `git status --short` | Segunda execução < 30 s, sem downloads, árvore limpa |
| US1-3 troca de versão | Mudar a versão de `k9s` num `mise.local.toml`; `task tools` | Só o `k9s` é instalado; apagar o `mise.local.toml` depois |
| SC-005 sem `latest` | `grep -vE '^\s*#' mise.toml \| grep -nE '"(latest\|)"\|= "[^"]*[\^~*]'` | Nenhuma linha |
| Atualização automática | `jq -r '.env.DISABLE_AUTOUPDATER' ~/.claude/settings.json` | `1` |

## História 2: diagnóstico

| Cenário | Comando | Esperado |
|---|---|---|
| US2-1 tudo pronto | `time task doctor; echo "exit=$?"` | Só ✔, `exit=0`, < 30 s |
| US2-2 versão divergente | `printf '[tools]\nk9s = "0.50.0"\n' > mise.local.toml && mise install k9s@0.50.0 && task doctor; echo "exit=$?"; rm mise.local.toml` | ✘ em `k9s` com encontrado e esperado; `exit` diferente de zero |
| US2-2b binário fora do mise | `mkdir -p /tmp/fake && printf '#!/bin/sh\necho fake\n' > /tmp/fake/kubectl && chmod +x /tmp/fake/kubectl && PATH=/tmp/fake:$PATH task doctor; echo "exit=$?"` | ✘ em `kubectl` com os dois caminhos; `exit` diferente de zero |
| US2-3 porta ocupada | `python3 -m http.server 18080 & DOCTOR_EXTRA_PORTS=18080 task doctor; echo "exit=$?"; kill %1` | ✘ em `porta 18080 (distro)`; `exit` diferente de zero |
| US2-4 Docker fora do ar | `DOCKER_HOST=unix:///tmp/nada.sock task doctor; echo "exit=$?"` | ✘ em `docker`; os demais itens aparecem; `exit` diferente de zero |
| US2-5 memória insuficiente | `DOCTOR_MIN_MEM_GB=999 task doctor; echo "exit=$?"` | ✘ em `memória total` com o valor medido; `exit` diferente de zero |
| FR-012 somente leitura | `git status --short; md5sum ~/.bashrc ~/.claude/settings.json` antes e depois do doctor | Nada muda |

## História 3: distro limpa

Requer aprovação do usuário para criar e remover a distro temporária.

```powershell
# Windows: a mesma imagem oficial da F0.1
wsl --import payin-clean-test $env:LOCALAPPDATA\WSL\payin-clean-test <rootfs-noble.tar.gz> --version 2
```

1. Ligar a integração do Docker Desktop para `payin-clean-test`.
2. Dentro dela, como usuário comum, seguir **só** o README do repositório.
3. Esperado: `task doctor` com `exit=0` (SC-001).
4. `wsl --unregister payin-clean-test`; conferir que `Ubuntu-24.04` e o Docker continuam ok (US3-2).
