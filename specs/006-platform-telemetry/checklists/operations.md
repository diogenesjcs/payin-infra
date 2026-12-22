# Operação Checklist: Telemetria da plataforma

**Purpose**: Avaliar os requisitos de operação da feature 006 (processo SDD §11)
**Created**: 2026-12-22
**Feature**: [spec.md](../spec.md) · [plan.md](../plan.md)

**Review Ownership**: checklist do revisor. Marcar `[x]` só quando o requisito estiver bem definido; não significa implementação concluída.

## Recriação e idempotência

- [ ] CHK001 Está claro o que se perde na recriação e o que volta do Git? [Clarity, Spec §Clarifications]
- [ ] CHK002 O pré-carregamento tem comportamento definido quando falha ou falta imagem? [Coverage, Spec §FR-012]
- [ ] CHK003 Há um ponto de decisão se o pré-carregamento não trouxer ganho? [Coverage, Research §R9]
- [ ] CHK004 Painéis e regras têm identidade estável, sem duplicar nem tocar objetos alheios? [Clarity, Data Model]
- [ ] CHK005 A meta de 15 minutos é medida em duas execuções? [Measurability, Spec §SC-005]

## Segredos e dados sensíveis

- [ ] CHK006 Toda senha nova tem origem, caminho e consumidor, e a senha padrão do chart sai de uso? [Completeness, Research §R6]
- [ ] CHK007 Os limites da redação (sem Luhn, CPF sem pontuação) estão explícitos e são aceitáveis? [Clarity, Research §R4]
- [ ] CHK008 Falso positivo e falso negativo da redação têm cenário? [Coverage, Spec §US2]

## Acesso e rede

- [ ] CHK009 Toda rota até o SigNoz sem autenticação está enumerada e tem cenário negativo? [Coverage, Research §R5, R7]
- [ ] CHK010 O caso de pessoa autenticada sem grupo está coberto? [Coverage, Spec §US3-3]
- [ ] CHK011 O Mailpit na rede `kind` não abre porta no host? [Clarity, Research §R7]

## Falhas e recursos

- [ ] CHK012 Está definido que a falha da telemetria não afeta os pods de negócio? [Coverage, Spec §Edge Cases]
- [ ] CHK013 Memória, limites e retenção estão declarados, com medição prevista? [Measurability, Research §R10]
- [ ] CHK014 As versões estão fixadas e os pontos "a confirmar" têm tarefa? [Completeness, Research §R1, Tasks]
- [ ] CHK015 O `down:purge` só roda com aprovação explícita? [Clarity, Spec §US6-2]
