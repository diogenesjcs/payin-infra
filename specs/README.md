# Índice de features

Comportamento vigente deste repositório. Specs entregues não mudam (*flow-forward*): uma mudança gera feature nova com `Substitui:` ou `Estende:`, e esta tabela é atualizada no mesmo commit.

| Feature | Etapas | Status | Relações |
|---|---|---|---|
| [001-workstation](001-workstation/spec.md) | F0.3, F0.4 | entregue (2026-12-21) | — |
| [002-corp-edge](002-corp-edge/spec.md) | F1.1 | entregue (2026-12-21) | Usa `lib/ports.sh` extraído do `doctor.sh` da 001, sem mudar o comportamento |
| [003-corp-tools](003-corp-tools/spec.md) | F1.2 | entregue (2026-12-22) | Estende o `compose.yaml`, as rotas e o `corp.sh` da 002 |
| [004-cluster-gitops](004-cluster-gitops/spec.md) | F1.3 | entregue (2026-12-22) | Estende o `compose.yaml` (memória do Traefik), o `corp.sh` (purge apaga o cluster), o `tofu.sh` e o módulo `gitlab` da 003; o conteúdo do cluster vive no repositório `gitops` (GitLab, espelhado em `payin-gitops`) |
| [005-platform-data](005-platform-data/spec.md) | F2.1 | entregue (2026-12-22) | Estende os módulos `openbao` e `keycloak` da 003, o `tofu.sh` e o `Taskfile.yml`; os manifestos de dados vivem no `gitops` (`operators/`, `data/payin-<amb>/`) |
| [006-platform-telemetry](006-platform-telemetry/spec.md) | F2.2 | entregue (2026-12-22) | Estende o `cluster.sh` da 004 (Mailpit na rede `kind`), os módulos `openbao` e `keycloak`, e o Kafka e a rede dos ambientes da 005 |
| [007-golden-path-platform](007-golden-path-platform/spec.md) | F3.1 | entregue (2026-12-22) | Estende o `cluster.sh` e o módulo `gitlab` da 004 (espelho para vários projetos) e o `bootstrap.sh` da 001; o conteúdo vive em `ci-templates`, `charts`, `speckit-payin` e `gitops` |
| [008-golden-path-service](008-golden-path-service/spec.md) | F3.2 | entregue (2026-12-22) | Estende a 007; o conteúdo vive em `kotlin-commons`, `hello-kotlin` e `gitops` |
