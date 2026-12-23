# Data Model: Peças do golden path

## Caminhos novos no OpenBao

| Caminho | Campos | Uso |
|---|---|---|
| `kv/platform/registry` | `username`, `password` | Argo CD lê charts OCI |
| `kv/<amb>/registry` | `username`, `password` | `imagePullSecrets` do ambiente |
| `kv/platform/gitlab-runner/integration-token` | `value` | Runner `integration` |

## Variáveis de CI do grupo `services`

| Variável | Proteção | Uso |
|---|---|---|
| `GITOPS_TOKEN` | mascarada, só branches protegidas | MR no `gitops` |

## Pasta de serviço no `gitops`

| Arquivo | Conteúdo | Quem escreve |
|---|---|---|
| `services/<nome>/<amb>/app.yaml` | `chartVersion` | pessoa |
| `services/<nome>/<amb>/values.yaml` | valores do chart | pessoa |
| `services/<nome>/<amb>/image.yaml` | `image.repository`, `image.tag`, `image.digest` | robô |
