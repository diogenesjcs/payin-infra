# Contrato: alvos `task` da feature 004

Todos rodam dentro da distro, em `~/src/payin-infra`. Saída no padrão da 001: uma linha por passo,
✔ ou ✘, sem valores de segredo. Abaixo, só o que é novo ou muda.

| Alvo | Efeito | Idempotência | Código de saída |
|---|---|---|---|
| `task up` (muda) | `up:corp` e depois `cluster:up` | Como os dois | 0 com os dois planos prontos |
| `task down` (muda) | `cluster:stop` e depois o `down` do compose | Sem cluster: só o compose | 0 |
| `task cluster:up` | Pré-voo (8443, OpenBao aberto, `tofu:apply` da F1.2 feito); cria ou religa o cluster; CA, CoreDNS, `tofu/cluster`, Argo CD, `root`; espera as aplicações (até 900 s) | No ar: confere e não muda nada | 0 com todas *Synced/Healthy*; ≠0 no pré-voo ou no tempo-limite, listando as fora |
| `task cluster:stop` | Para os nós (`docker stop`) | Parado ou inexistente: não faz nada | 0 |
| `task cluster:recreate` | Com confirmação (`payin-cluster`), apaga o cluster e roda `cluster:up` | — | 0 como `cluster:up`; ≠0 sem confirmação (nada muda) |
| `task down:purge` (muda) | Também apaga o cluster e move o estado de `tofu/cluster` | — | Como na F1.2 |
| `task tofu:apply` (muda) | Confere se o `payin-gitops` existe (import e espelho); aplica `cluster` se o cluster existir | "No changes" em todos os módulos aplicados | Como na F1.2 |
| `task github:mirror` | Lê a chave pública do espelho e a registra como *deploy key* com escrita no `payin-gitops` | Chave já registrada: não faz nada | 0; ≠0 sem o repositório ou sem o espelho |

## Confirmações

```text
cluster:recreate  interativo: digitar payin-cluster   ·  não interativo: CONFIRM=payin-cluster
down:purge        como na F1.2 (payin-corp), agora apaga também o cluster
```

## Ordem dos comandos do bloco

```text
task up                 # primeira vez: plano corporativo + cluster
task github:mirror      # uma vez, depois de criado o payin-gitops (aprovação)
task tofu:apply         # liga o espelho e passa a importar o gitops do GitHub
```
