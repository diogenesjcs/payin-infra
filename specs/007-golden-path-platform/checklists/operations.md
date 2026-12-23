# Operação Checklist: Peças do golden path

**Created**: 2026-12-22 · **Feature**: [spec.md](../spec.md) · [plan.md](../plan.md)

**Review Ownership**: checklist do revisor. `[x]` significa requisito bem definido, não implementação concluída.

- [ ] CHK001 Está claro o que se perde na recriação do cluster e no `down:purge` antes dos espelhos? [Clarity, Plan §Complexity]
- [ ] CHK002 Repetir um pipeline não duplica versão, imagem nem MR? [Coverage, Spec §Edge Cases]
- [ ] CHK003 Cada credencial nova tem escopo mínimo, origem e consumidor? [Completeness, Data Model]
- [ ] CHK004 O privilégio está restrito ao runner `integration`, com cenário negativo? [Coverage, Spec §SC-003]
- [ ] CHK005 A credencial do robô só existe em branches protegidas? [Clarity, Spec §FR-011]
- [ ] CHK006 Memória de repouso e de pico estão estimadas? [Measurability, Research §R10]
- [ ] CHK007 As versões estão fixadas e o item "a confirmar" tem plano B? [Completeness, Research §R8]
