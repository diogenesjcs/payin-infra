# Operação Checklist: Dados da plataforma no cluster

**Purpose**: Avaliar se os requisitos de operação da feature 005 estão completos, claros e consistentes: recriação, idempotência, segredos, falhas e recursos (processo SDD §11)
**Created**: 2026-12-22
**Feature**: [spec.md](../spec.md) · [plan.md](../plan.md)

**Review Ownership**: checklist do revisor. Marcar `[x]` só quando o critério de qualidade do requisito estiver satisfeito; não significa implementação concluída.

**Profundidade**: padrão · **Público**: revisor do PR · **Foco**: operação

## Recriação e idempotência

- [x] CHK001 Está claro o que se perde numa recriação (dados de teste) e o que volta do Git e da prova? [Clarity, Spec §Edge Cases]
- [x] CHK002 A ordem entre operadores, ambientes e instâncias de dados está definida (ondas) e evita falhas por CRD ausente? [Completeness, Research §R2]
- [x] CHK003 A segunda execução de `tofu:apply` não troca senhas, e a rotação é um comando explícito? [Measurability, Research §R3, Contract]
- [x] CHK004 A prova é idempotente (schema sem versão nova, `Job` apagado ao fim)? [Clarity, Contract]

## Segredos

- [x] CHK005 Toda senha nova tem origem, caminho no cofre, `Secret` e consumidor definidos? [Completeness, Data Model §Caminhos novos]
- [x] CHK006 A CA no ambiente leva só a parte pública, sem a chave? [Clarity, Data Model]
- [x] CHK007 A escrita no registry sem segredo novo (conta de serviço) tem alternativa registrada caso não funcione? [Coverage, Research §R5]
- [x] CHK008 Há verificação de que o `gitops` público não contém senhas de dados? [Coverage, Spec §SC-006]

## Rede e acesso

- [x] CHK009 Cada liberação de rede nova tem motivo, direção e alcance mínimo, e está nas exceções do plano? [Evidence, Research §R7, Plan §Complexity Tracking]
- [x] CHK010 O isolamento entre ambientes tem cenário negativo para PostgreSQL, Kafka e Valkey? [Coverage, Spec §US5-2]
- [x] CHK011 O mapeamento de grupos para papéis do registry está completo (três grupos)? [Completeness, Research §R5]
- [x] CHK012 Está claro que só o Apicurio é exposto fora do cluster, com verificação? [Coverage, Spec §FR-008]

## Falhas

- [x] CHK013 O comportamento com o cofre fechado ou caminho ausente está definido, com o que `cluster:up` mostra? [Coverage, Spec §Edge Cases]
- [x] CHK014 O *failover* do PostgreSQL tem cenário e resultado esperado objetivo? [Measurability, Spec §US1-5]

## Recursos e versões

- [x] CHK015 Todas as versões estão fixadas, incluindo as imagens escolhidas pelos operadores? [Completeness, Research §R1]
- [x] CHK016 A memória esperada por componente está declarada, as quotas ajustadas e a medição prevista? [Measurability, Research §R10, Spec §SC-005]
- [x] CHK017 O tempo de recriação continua com meta (< 15 min) e cenário que mede? [Measurability, Spec §SC-002]
