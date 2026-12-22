# Specification Quality Checklist: Cluster local com GitOps e fechamento da F1

**Purpose**: Validar a completude e a qualidade da especificação antes do plano
**Created**: 2026-12-22
**Feature**: [spec.md](../spec.md)

**Review Ownership**: checklist do revisor. Marcar `[x]` só quando o critério estiver satisfeito.

## Content Quality

- [ ] CHK001 A spec descreve o quê e o porquê, deixando versões e mecanismos para o plano e o research?
- [ ] CHK002 Cada história tem prioridade, motivo e teste independente?
- [ ] CHK003 As seções obrigatórias estão preenchidas?

## Requirement Completeness

- [ ] CHK004 Não restam marcadores `[NEEDS CLARIFICATION]`; as três decisões da pessoa estão nas clarificações?
- [ ] CHK005 Os requisitos são testáveis e cada um tem cenário ou critério que o verifica?
- [ ] CHK006 Os critérios de sucesso são mensuráveis (tempos, contagens, códigos HTTP)?
- [ ] CHK007 Os casos de borda cobrem porta ocupada, cofre fechado, GitLab lento, GitHub ausente e CA recriada?
- [ ] CHK008 O escopo está delimitado (F2, tag `integration`, chart base, políticas de borda fora)?
- [ ] CHK009 Dependências e premissas (F1.2 entregue, memória, `gh` autenticado) estão explícitas?

## Feature Readiness

- [ ] CHK010 Os critérios de saída da issue #19 aparecem como SC-001, SC-003 e SC-007?
- [ ] CHK011 As aprovações exigidas pela issue (criar `payin-gitops`, apagar volumes) aparecem nos cenários que as usam?
- [ ] CHK012 A mudança de token para *deploy key* em relação ao texto da issue está registrada?
