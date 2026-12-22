# Specification Quality Checklist: Telemetria da plataforma

**Purpose**: Validar a completude e a qualidade da spec antes do plano
**Created**: 2026-12-22
**Feature**: [spec.md](../spec.md)

**Review Ownership**: checklist do revisor. Marcar `[x]` só depois de conferir.

## Content Quality

- [ ] CHK001 A spec descreve capacidades verificáveis e cita ferramentas só quando uma ADR já as decidiu
- [ ] CHK002 As duas respostas da pessoa e as três decisões do agente estão refletidas nos requisitos
- [ ] CHK003 Todas as seções obrigatórias estão preenchidas

## Requirement Completeness

- [ ] CHK004 Nenhum marcador [NEEDS CLARIFICATION] restante
- [ ] CHK005 Cada requisito é testável e tem cenário ou comando no quickstart
- [ ] CHK006 Os critérios de sucesso são mensuráveis
- [ ] CHK007 Os critérios de saída da issue #21 e o critério de pronto da F2 estão cobertos
- [ ] CHK008 Os casos de borda cobrem SigNoz, Keycloak e Mailpit fora do ar, laço de logs e falta de memória
- [ ] CHK009 O fora de escopo separa o que vai para F3 e F4

## Feature Readiness

- [ ] CHK010 Cada história tem teste independente
- [ ] CHK011 A consequência do modo *impersonation* está clara e aceita
