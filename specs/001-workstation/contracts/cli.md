# Contrato de linha de comando

Interface que pessoas, agentes e o CI podem usar. Mudanças incompatíveis exigem feature nova.

## `scripts/bootstrap.sh` e `task tools`

| Aspecto | Contrato |
|---|---|
| Entrada | Nenhum argumento. Lê `mise.toml` e `MISE_VERSION` do próprio script |
| Privilégio | Usuário comum; nunca chama `sudo` |
| Efeitos | Instala ou atualiza o mise para a versão fixada; `mise trust`; `mise install`; linha de ativação no `~/.bashrc` (uma vez); `DISABLE_AUTOUPDATER=1` em `~/.claude/settings.json`, preservando as demais chaves |
| Idempotência | Segunda execução: nenhum download, nenhuma alteração de arquivo, código 0 |
| Saída | Uma linha por etapa; erros em stderr |
| Código | 0 em sucesso; ≠ 0 se qualquer etapa falhar, com a etapa identificada |

`task tools` é exatamente `scripts/bootstrap.sh`.

## `scripts/doctor.sh` e `task doctor`

| Aspecto | Contrato |
|---|---|
| Entrada | Nenhum argumento. Variáveis opcionais: `DOCTOR_MIN_MEM_GB` (padrão 23; vale o maior entre 23 e o valor), `DOCTOR_EXTRA_PORTS` (portas acrescentadas à lista, separadas por espaço) |
| Efeitos | Nenhum (somente leitura); não usa rede; nunca imprime tokens |
| Ordem | `config` → `versões` → `memória` → `portas` → `docker` |
| Continuidade | Todos os itens rodam, mesmo depois de um ✘ |
| Código | `scripts/doctor.sh`: 0 se nenhum ✘, 1 caso contrário. `task doctor` repassa sucesso como 0 e falha como código diferente de zero (o `task` usa 201) |

### Formato da saída

```text
== versões
✔ kubectl            1.38.0
✘ claude             encontrado=2.1.360 (~/.local/bin/claude)  esperado=2.1.353 (mise)
== memória
✔ memória total      23 GiB
== portas
✔ porta 80           livre (windows, distro)
✘ porta 443          ocupada (windows, PID 4120)
== docker
✔ docker             28.5.1

2 de 24 itens falharam
```

- Uma linha por item: símbolo, nome alinhado, valor.
- No ✘: `encontrado=` e `esperado=` quando houver um valor esperado; senão, o motivo.
- Última linha: `todos os N itens passaram` ou `X de N itens falharam`.
