# Operação Checklist: Cluster local com GitOps e fechamento da F1

**Purpose**: Avaliar se os requisitos de operação da feature 004 estão completos, claros e consistentes: recriação, idempotência, segredos, falhas e recursos (processo SDD §11)
**Created**: 2026-12-22
**Feature**: [spec.md](../spec.md) · [plan.md](../plan.md)

**Review Ownership**: checklist do revisor. Marcar `[x]` só quando o critério de qualidade do requisito estiver satisfeito; não significa implementação concluída.

**Profundidade**: padrão · **Público**: revisor do PR · **Foco**: operação

## Recriação e idempotência

- [x] CHK001 Os estados do cluster (inexistente, parado, no ar) e o alvo que leva de um a outro estão definidos sem ambiguidade? [Clarity, Data Model §Cluster, Contract]
- [x] CHK002 Está claro que `cluster:recreate` não afeta o plano corporativo, com cenário que verifica? [Coverage, Spec §US6-2, Quickstart]
- [x] CHK003 O que precisa ser refeito a cada recriação (auth Kubernetes, CoreDNS, CA nos nós) está listado e automatizado? [Completeness, Research §R2, §R3, §R6]
- [x] CHK004 A restauração do `gitops` depois de um `down:purge` está definida, inclusive quando o `payin-gitops` ainda não existe? [Coverage, Spec §FR-012, Research §R9]
- [x] CHK005 A segunda execução de `cluster:up` e de `tofu:apply` tem resultado esperado objetivo? [Measurability, Contract]

## Segredos

- [x] CHK006 Todo segredo novo (deploy token, token do Runner, chave da CA, client secret do Argo CD) tem origem, caminho no cofre e consumidor definidos? [Completeness, Data Model §Caminhos novos]
- [x] CHK007 O `gitops` público tem verificação de que não contém valores? [Coverage, Spec §FR-014, §SC-006]
- [x] CHK008 A chave da CA no cluster está registrada como exceção, com motivo e alternativa rejeitada? [Evidence, Plan §Complexity Tracking]
- [x] CHK009 O isolamento de leitura do cofre por ambiente está definido e tem cenário negativo? [Coverage, Spec §FR-008, §US3-3]

## Identidade e acesso

- [x] CHK010 O mapeamento de grupos do Keycloak para papéis do Argo CD está completo (três grupos)? [Completeness, Spec §FR-007, Research §R5]
- [x] CHK011 O desligamento do `admin` local tem momento definido e verificação? [Clarity, Spec §US2-5]
- [x] CHK012 O escopo da *deploy key* (um repositório, escrita) está definido e verificável? [Measurability, Spec §US5-2]

## Falhas e borda

- [x] CHK013 O comportamento com a porta 8443 ocupada, o cofre fechado e a F1.2 incompleta está definido com mensagem e código de saída? [Coverage, Spec §Edge Cases, Contract]
- [x] CHK014 O tempo-limite de espera das aplicações está definido, com o que o comando mostra ao estourar? [Clarity, Contract, Research §R4]
- [x] CHK015 O comportamento offline (GitHub inacessível) está definido sem bloquear a subida? [Coverage, Spec §Edge Cases]

## Recursos e versões

- [x] CHK016 Todas as versões estão fixadas, com motivo para não usar as majors recém-lançadas? [Completeness, Research §R1]
- [x] CHK017 A memória esperada por componente está declarada, com medição no fechamento? [Measurability, Plan §Consumo, Spec §SC-005]
- [x] CHK018 As portas publicadas pelo cluster estão limitadas a loopback, com verificação? [Coverage, Spec §FR-003, §US1-4]
