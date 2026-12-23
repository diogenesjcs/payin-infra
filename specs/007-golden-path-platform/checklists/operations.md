# Operação Checklist: Peças do golden path

**Created**: 2026-12-22 · **Feature**: [spec.md](../spec.md) · [plan.md](../plan.md)

**Review Ownership**: checklist do revisor. `[x]` significa requisito bem definido, não implementação concluída.

- [x] CHK001 Está claro o que se perde na recriação do cluster e no `down:purge` antes dos espelhos? [Clarity, Plan §Complexity]
- [x] CHK002 Repetir um pipeline não duplica versão, imagem nem MR? [Coverage, Spec §Edge Cases]
- [x] CHK003 Cada credencial nova tem escopo mínimo, origem e consumidor? [Completeness, Data Model]
- [x] CHK004 O privilégio está restrito ao runner `integration`, com cenário negativo? [Coverage, Spec §SC-003]
- [x] CHK005 A credencial do robô só existe em branches protegidas? [Clarity, Spec §FR-011]
- [x] CHK006 Memória de repouso e de pico estão estimadas? [Measurability, Research §R10]
- [x] CHK007 As versões estão fixadas e o item "a confirmar" tem plano B? [Completeness, Research §R8]

## Notes

- Revisado e marcado pelo agente em 2026-12-22, por delegação explícita da pessoa ("aprovar PRs, fazer merge").
