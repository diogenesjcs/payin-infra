# Contrato: alvos `task` da feature 006

Rodam dentro da distro, em `~/src/payin-infra`. Uma linha por passo, ✔ ou ✘, sem valores de segredo.

| Alvo | Efeito | Idempotência | Código de saída |
|---|---|---|---|
| `task cluster:up` (muda) | Pré-carrega `cluster/images.list`, liga o Mailpit à rede `kind`, cria `payin-ca` em `observability` | Pula o que já existe | Falha de pré-carregamento avisa e segue |
| `task cluster:recreate` (muda) | Igual, com o tempo do pré-carregamento na saída | — | Como na F1.3 |
| `task tofu:apply` (muda) | Senhas da telemetria, `teste-externo`, retorno do client `signoz` | "No changes" na segunda execução | Como na F1.2 |
| `task telemetry:probe ENV=dev\|hml` | Roda o `Job` da prova e consulta o SigNoz | Usa ids novos a cada execução | 0 só se todos os passos passarem |
| `task telemetry:alert-test` | Emite `payin_alert_test`, espera o e-mail e zera a métrica | Pode repetir | 0 se o e-mail chegar em 5 min |

## Saída da prova

```text
✔ log pesquisável com atributos k8s (N s)
✔ trace com erro pesquisável e ligado ao log
✔ amostragem: 200 enviados, N guardados, métrica = 200
✔ redação: 0 valores sensíveis em logs e spans
✔ valores inofensivos intactos
```
