# Contrato: alvos `task` da feature 005

Todos rodam dentro da distro, em `~/src/payin-infra`. Saída no padrão da 001: uma linha por passo,
✔ ou ✘, sem valores de segredo. Abaixo, só o que é novo ou muda.

| Alvo | Efeito | Idempotência | Código de saída |
|---|---|---|---|
| `task tofu:apply` (muda) | Também gera as senhas de dados e grava `kv/<amb>/...`; cria os clients `apicurio-ui` e `apicurio-api` | "No changes" na segunda execução; senhas não mudam | Como na F1.2 |
| `task cluster:up` (muda) | Igual à F1.3; espera também as aplicações de dados (mesmo limite de 900 s) | Como na F1.3 | 0 com todas *Synced/Healthy* |
| `task data:probe ENV=dev\|hml` | Constrói a imagem da prova, carrega no kind, roda o `Job` no ambiente, mostra o resultado e apaga o `Job` | Pode rodar de novo: o schema não ganha versão nova | 0 só se todos os passos passarem; ≠0 com o passo que falhou |

## Saída da prova

```text
✔ schema payin.platform.probe.v1-value registrado (id N)
✔ regra global BACKWARD ativa
✔ versão incompatível recusada
✔ mensagem Avro produzida e consumida (igual)
✔ banco prova pelo pooler
✔ valkey PING/SET/GET
```

## Ordem dos comandos do bloco

```text
task tofu:apply          # senhas de dados e clients do Keycloak
# merge dos MRs do gitops: operadores, data-dev, data-hml
task data:probe ENV=dev
task data:probe ENV=hml
```
