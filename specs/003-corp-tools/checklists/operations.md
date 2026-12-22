# Operação Checklist: Ferramentas corporativas configuradas por código

**Purpose**: Avaliar se os requisitos de operação da feature 003 estão completos, claros e consistentes: recriação, idempotência, segredos, falhas e recursos (processo SDD §11)
**Created**: 2026-12-21
**Feature**: [spec.md](../spec.md) · [plan.md](../plan.md)

**Review Ownership**: checklist do revisor. Marcar `[x]` só quando o critério de qualidade do requisito estiver satisfeito; não significa implementação concluída.

**Marcação**: itens marcados pelo agente por instrução explícita do usuário em 2026-12-21.

**Profundidade**: padrão · **Público**: revisor do PR · **Foco**: operação

## Recriação e idempotência

- [x] CHK001 A ordem dos comandos do bloco (`secrets:init`, `up:corp`, `vault:init` uma vez, `tofu:apply`) é a mesma na spec, no contrato, no quickstart e no README planejado? [Consistency, Spec §FR-020, Contract]
- [x] CHK002 "Volta ao mesmo estado" (SC-002) está definido de forma objetiva (cofre aberto, "No changes" nos três módulos)? [Measurability, Spec §SC-002]
- [x] CHK003 Está definido o que acontece com o OpenBao, o estado do OpenTofu e o token do GitLab depois de um `down:purge`, para a subida seguinte começar limpa? [Coverage, Spec §FR-017, Research §R15]
- [x] CHK004 A idempotência do `vault:init` e do `gitlab:token` está definida, inclusive quando o `gitlab:token` sempre recria? [Clarity, Contract]
- [x] CHK005 A independência entre os módulos (nenhum lê o estado de outro) está justificada, e a ordem tem motivo explícito? [Clarity, Research §R2, §R8]

## Segredos

- [x] CHK006 A divisão entre segredos gerados e produzidos é consistente entre spec, data-model, research e convenções (FR-021)? [Consistency, Data Model]
- [x] CHK007 O requisito de não expor segredos cobre variáveis de ambiente dos contêineres, saída dos comandos e estado do OpenTofu, cada um com verificação? [Coverage, Spec §FR-008, §SC-006, Quickstart]
- [x] CHK008 O mecanismo de entrega dos segredos aos contêineres tem medição registrada e alternativa rejeitada? [Evidence, Research §R1]
- [x] CHK009 A chave de abertura no disco e a parte única estão registradas como concessão local, com lugar onde a pessoa lê isso? [Completeness, Spec §FR-007, Plan §Complexity Tracking]
- [x] CHK010 A validade e a renovação do token de administração do GitLab estão definidas com números? [Measurability, Spec §FR-012, Research §R9]

## Identidade e acesso

- [x] CHK011 As limitações do GitLab CE (aprovação, administrador por grupo, senha por papel) estão todas registradas com a alternativa escolhida? [Completeness, Spec §Clarifications, §Assumptions]
- [x] CHK012 O acesso de emergência (root) está definido sem enfraquecer FR-016 para os usuários SSO? [Clarity, Spec §FR-016, §US3-4]
- [x] CHK013 As políticas do OpenBao por grupo estão especificadas com caminhos, e o caso "fora dos grupos" tem resultado definido? [Coverage, Research §R12, Spec §US3-6]
- [x] CHK014 Remover alguém de `platform-admins` tem efeito definido no GitLab? [Edge Case, Spec §Edge Cases]

## Falhas

- [x] CHK015 Cada pré-requisito do `tofu:apply` (plano parado, cofre não inicializado ou fechado, frase ausente ou errada) tem mensagem e código de saída? [Coverage, Contract, Spec §Edge Cases]
- [x] CHK016 O comportamento do `up:corp` com o cofre não inicializado (aviso, código 0) e com o cofre inicializado sem chave (erro) está definido sem ambiguidade? [Clarity, Contract]
- [x] CHK017 O tempo de espera da primeira subida do GitLab está definido e é coerente com a SC-004? [Consistency, Research §R14, Spec §SC-004]
- [x] CHK018 O `down:purge` sem confirmação está definido como "nada muda", com verificação? [Measurability, Contract, Quickstart]

## Portas e recursos

- [x] CHK019 A porta 2222 entra no pré-voo e é publicada só em loopback, com verificação? [Coverage, Spec §FR-018, §FR-019]
- [x] CHK020 Cada serviço novo tem consumo esperado e limite, e o modo de medir (RSS do cgroup) está definido para todos, inclusive imagens sem `sh`? [Measurability, Plan §Consumo de recursos, Quickstart]
- [x] CHK021 A premissa de memória do WSL (24 GB) está declarada junto com a soma do plano corporativo e o que a F1.3 vai acrescentar? [Assumption, Spec §Assumptions]
