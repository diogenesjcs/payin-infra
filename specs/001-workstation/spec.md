# Feature Specification: Estação de trabalho pronta com um comando

**Feature Branch**: `001-workstation`

**Created**: 2026-12-21

**Status**: Draft

**Etapas do roadmap**: F0.3 e F0.4 ([issues #3 e #4](https://github.com/diogenesjcs/payin-architecture/milestone/1))

**Input**: User description: "Estação de trabalho: ferramentas fixadas instaladas com um comando e diagnóstico de prontidão"

## Clarifications

### Session 2026-12-21

- Q: O comando de instalação também deve instalar, em versão fixada, as ferramentas de SDD (Spec Kit e Claude Code), ou elas ficam como passos do README? → A: `task tools` instala também as ferramentas de SDD, em versão fixada.
- Q: O diagnóstico deve falhar sempre que uma porta reservada estiver ocupada, ou aceitar quando quem ocupa é um componente da própria plataforma? → A: Falha sempre; nesta feature o diagnóstico é de pré-voo, e uma feature futura o estende quando a F1 subir serviços.
- Q: Como o Claude Code deve ser fixado, já que ele se atualiza sozinho por padrão? → A: Versão fixada no código, atualização automática desligada pelo `task tools`, e o `task doctor` confere a versão exata.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Instalar todas as ferramentas com um comando (Priority: P1)

A pessoa operadora tem a distro preparada (F0.1) e um clone deste repositório. Ela roda um único
comando e recebe todas as ferramentas da estação nas versões fixadas no repositório. Rodar de novo
não muda nada.

**Why this priority**: sem as ferramentas nenhuma fase seguinte começa, e versões diferentes entre
máquinas quebram a recriação do ambiente.

**Independent Test**: numa distro com só o clone, rodar o comando de instalação e conferir que cada
ferramenta responde com a versão fixada.

**Acceptance Scenarios**:

1. **Given** uma distro sem nenhuma das ferramentas, **When** a pessoa roda `task tools`,
   **Then** o comando termina com código 0 e cada ferramenta da lista (FR-002) responde com a
   versão fixada no repositório.
2. **Given** `task tools` já rodou com sucesso, **When** a pessoa roda `task tools` de novo,
   **Then** o comando termina com código 0, nada é baixado nem alterado, e as versões continuam as
   mesmas.
3. **Given** uma versão foi alterada no arquivo de versões, **When** a pessoa roda `task tools`,
   **Then** só a ferramenta alterada é instalada na nova versão.

---

### User Story 2 - Saber se a estação está pronta (Priority: P2)

Antes de subir qualquer coisa, a pessoa roda um diagnóstico que diz, item por item, se a estação
atende aos requisitos: versões, memória, portas e acesso ao Docker. Uma falha diz o que está errado
e o comando termina com erro.

**Why this priority**: transforma "deveria funcionar" em uma verificação objetiva, usada no fim de
cada fase e por agentes no começo de cada sessão.

**Independent Test**: com a estação pronta, `task doctor` termina com código 0; provocar cada falha
(porta ocupada, versão divergente, Docker parado) e conferir que o item correspondente aparece como
falho e o código de saída é diferente de zero.

**Acceptance Scenarios**:

1. **Given** a estação com todas as ferramentas nas versões fixadas, memória suficiente, portas
   livres e Docker acessível, **When** a pessoa roda `task doctor`, **Then** cada item aparece com
   ✔ e o código de saída é 0.
2. **Given** uma ferramenta instalada em versão diferente da fixada, **When** a pessoa roda
   `task doctor`, **Then** o item aparece com ✘, mostra a versão encontrada e a esperada, e o
   código de saída é diferente de zero.
3. **Given** uma das portas reservadas ocupada por outro processo, **When** a pessoa roda
   `task doctor`, **Then** o item da porta aparece com ✘ e identifica a porta.
4. **Given** o Docker Desktop parado, **When** a pessoa roda `task doctor`, **Then** o item do
   Docker aparece com ✘ e os demais itens continuam sendo verificados.
5. **Given** o WSL com menos de 23 GB de memória total, **When** a pessoa roda `task doctor`,
   **Then** o item de memória aparece com ✘ e mostra o valor encontrado.

---

### User Story 3 - Preparar uma máquina limpa só com o README (Priority: P3)

Uma pessoa que nunca viu o repositório parte de uma distro limpa, segue apenas o README e chega a
`task doctor` passando, sem ajuda nem passos fora do documento.

**Why this priority**: é o critério de pronto da fase F0 e a prova do princípio "recriável sem
passos manuais".

**Independent Test**: criar uma distro temporária, seguir o README do começo ao fim, rodar
`task doctor` e remover a distro.

**Acceptance Scenarios**:

1. **Given** uma distro Ubuntu 24.04 recém-criada, com Docker Desktop integrado e sem nenhuma
   ferramenta, **When** a pessoa segue só o README, **Then** `task doctor` termina com código 0.
2. **Given** o teste em distro limpa terminou, **When** a distro temporária é removida,
   **Then** a distro principal e o Docker Desktop continuam funcionando sem alteração.

---

### Edge Cases

- **Sem rede ou download interrompido** no meio do `task tools`: o comando falha com mensagem clara
  e uma nova execução retoma sem deixar ferramenta pela metade.
- **Ferramenta já instalada fora do gerenciador** (por exemplo, `kubectl` do sistema no `PATH`):
  `task doctor` verifica a versão que de fato será executada e falha se ela divergir.
- **Gerenciador de versões ausente**: `task tools` o instala antes das ferramentas.
- **`task` ausente numa distro limpa**: o README diz como obter o primeiro executável.
- **Porta ocupada no Windows e livre na distro** (ou o contrário): conta como ocupada, porque o
  host Windows também publica as portas reservadas.
- **Porta ocupada pela própria plataforma** (depois que a F1 subir serviços): conta como
  ocupada. Nesta feature o diagnóstico é de pré-voo; uma feature futura o estende para reconhecer
  componentes da plataforma.
- **Docker acessível, mas sem permissão** do usuário: conta como falha do item Docker.
- **Limite de requisições anônimas do GitHub** numa instalação do zero: com o cliente do GitHub
  autenticado, a instalação usa o token dele; sem token, a falha por limite aparece com mensagem
  que diz como resolver.
- **Interop do WSL desligado**: o item de portas do Windows aparece com ✘ e o motivo, sem
  interromper os demais.
- **Ferramenta removida do arquivo de versões**: deixa de ser verificada e de estar ativa; a cópia
  baixada pode ficar no disco.
- **Ferramenta que se atualiza sozinha** (Claude Code): se a versão em execução mudar fora do
  repositório, `task doctor` falha no item, e `task tools` restaura a versão fixada.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: O repositório MUST declarar a versão exata de cada ferramenta da estação num único
  arquivo versionado, sem `latest` nem faixas de versão
  ([ADR-0036](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0036-politica-de-versoes.md)).
- **FR-002**: As ferramentas fixadas MUST incluir: kind, kubectl, helm, k9s, task, OpenTofu,
  mkcert, JDK 25, Go, Gradle, k6, cliente do OpenBao, cliente do GitHub e cliente do GitLab
  ([roadmap F0](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/roadmap.md#f0--estação-de-trabalho)).
- **FR-003**: As ferramentas fixadas MUST incluir também as de SDD: Spec Kit (na versão do
  [processo SDD](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/sdd-process.md))
  e Claude Code, instaladas pelo mesmo comando. A atualização automática do Claude Code MUST ficar
  desligada; atualizar é trocar a versão fixada no repositório.
- **FR-004**: `task tools` MUST instalar o gerenciador de versões quando ele faltar e depois todas
  as ferramentas fixadas, sem exigir privilégio de administrador.
- **FR-005**: `task tools` MUST ser idempotente: uma segunda execução seguida termina com sucesso
  sem baixar nem alterar nada.
- **FR-006**: `task doctor` MUST comparar a versão efetivamente executada de cada ferramenta com a
  fixada, incluindo as ferramentas de SDD (FR-003).
- **FR-007**: `task doctor` MUST verificar que a memória total visível na distro, sem contar o
  swap, é de pelo menos 23 GiB (o `.wslconfig` de 24 GB aparece como pouco mais de 23 GiB).
- **FR-008**: `task doctor` MUST verificar que as portas reservadas nas
  [convenções](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md)
  (80, 443, 2222, 6443 e 8443) estão livres, no host Windows e na distro. Ocupada significa
  qualquer processo escutando na porta, em qualquer endereço local, IPv4 ou IPv6.
- **FR-009**: `task doctor` MUST verificar que o Docker responde de dentro da distro para o usuário
  atual.
- **FR-010**: `task doctor` MUST mostrar um item por verificação, com ✔ ou ✘, e no caso de ✘ o valor
  encontrado e o esperado.
- **FR-011**: `task doctor` MUST executar todas as verificações mesmo quando uma falha, e terminar
  com código diferente de zero se qualquer uma falhar.
- **FR-012**: `task doctor` MUST ser somente leitura: não instala, não altera e não para nada.
- **FR-013**: O README MUST conter o passo a passo completo de uma distro limpa até `task doctor`
  passando, listando as entradas que só a pessoa fornece (login no `gh`, por exemplo).
- **FR-014**: Fora do repositório e dos diretórios do gerenciador de versões, `task tools` MUST
  alterar só duas coisas: uma linha de ativação no `~/.bashrc` e a chave que desliga a atualização
  automática nas configurações do Claude Code, preservando o resto do arquivo.
- **FR-015**: A instalação MUST usar o token do cliente do GitHub, quando existir, para baixar
  ferramentas, sem gravá-lo em arquivo nem mostrá-lo na saída.
- **FR-016**: Nenhum token ou credencial MUST aparecer no repositório nem na saída de
  `task tools` e `task doctor`.
- **FR-017**: Parâmetros de teste do diagnóstico MUST apenas endurecer as verificações
  (mais memória exigida, mais portas), nunca relaxá-las.

### Key Entities

- **Ferramenta fixada**: nome, versão exata e comando que informa a versão em execução.
- **Item de diagnóstico**: nome, resultado (✔/✘), valor encontrado e valor esperado.
- **Porta reservada**: número e finalidade, vindos das convenções.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Numa distro limpa, seguir o README até `task doctor` passando exige no máximo as
  entradas listadas no próprio README e nenhum outro passo.
- **SC-002**: A segunda execução seguida de `task tools` termina em menos de 30 segundos e não
  altera nenhuma versão, medida numa estação em que a primeira execução terminou com sucesso.
- **SC-003**: `task doctor` termina em menos de 30 segundos numa estação pronta, sem depender de
  rede.
- **SC-004**: Cada uma das falhas provocadas nos cenários da história 2 é detectada: 100% dos itens
  quebrados aparecem com ✘, e nenhum item saudável aparece com ✘.
- **SC-005**: Nenhuma versão no arquivo de versões é `latest`, faixa ou vazia.

## Assumptions

- A distro `Ubuntu-24.04` com 24 GB e integração com o Docker Desktop já existe (F0.1). Criá-la não
  faz parte desta feature.
- A autenticação no GitHub é uma entrada do README. Numa distro limpa, o primeiro clone pode ser
  feito por HTTPS sem autenticação, porque o repositório é público; o `gh` fixado chega pelo
  `task tools`.
- As versões escolhidas são as estáveis mais recentes na data da F0.3, registradas no fechamento
  da issue, conforme a ADR-0036.
- A distro temporária do teste da história 3 é criada e removida pela pessoa operadora, com
  aprovação, e não por um alvo do repositório.
- O interop do WSL com o Windows está ligado (padrão), porque as portas do Windows são lidas por
  ele.
- A instalação completa precisa de cerca de 5 GB livres na distro; o consumo esperado é de 3 a
  4 GB.
- As cópias de Spec Kit, Claude Code e uv instaladas à mão na F0.2 são removidas uma única vez
  nesta estação; FR-006 garante que qualquer sobra seja detectada.
- Memória e portas são verificadas contra os valores das convenções; mudanças nelas entram por
  feature nova que estende esta.
