# Índice de features

Comportamento vigente deste repositório. Specs entregues não mudam (*flow-forward*): uma mudança gera feature nova com `Substitui:` ou `Estende:`, e esta tabela é atualizada no mesmo commit.

| Feature | Etapas | Status | Relações |
|---|---|---|---|
| [001-workstation](001-workstation/spec.md) | F0.3, F0.4 | entregue (2026-12-21) | — |
| [002-corp-edge](002-corp-edge/spec.md) | F1.1 | entregue (2026-12-21) | Usa `lib/ports.sh` extraído do `doctor.sh` da 001, sem mudar o comportamento |
| [003-corp-tools](003-corp-tools/spec.md) | F1.2 | entregue (2026-12-22) | Estende o `compose.yaml`, as rotas e o `corp.sh` da 002 |
