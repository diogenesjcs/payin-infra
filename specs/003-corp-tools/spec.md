# Feature Specification: Ferramentas corporativas configuradas por código

**Feature Branch**: `003-corp-tools`

**Created**: 2026-12-21

**Status**: Entregue (2026-12-22)

**Etapas do roadmap**: F1.2 ([issue #18](https://github.com/diogenesjcs/payin-architecture/issues/18)), bloco da [ADR-0039](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0039-roadmap-condensado-e-sdd-por-bloco.md)

**Input**: User description: "GitLab, Keycloak e OpenBao no compose, configurados por código, com login único no GitLab pelo Keycloak"

## Clarifications

### Session 2026-12-21

- Q: O GitLab CE não tem aprovação obrigatória de MR (recurso pago), e a ADR-0027 pede MR com aprovação obrigatória. Como tratar? → A: Aceitar o limite do CE. A `main` fica protegida (só por MR), o merge é squash, a aprovação é possível e visível, mas não bloqueia. A limitação vai como nota datada na ADR-0027.
- Q: Quais projetos o OpenTofu cria no GitLab neste bloco? → A: Todos os grupos da ADR-0029, mas só os projetos da plataforma (`gitops`, `ci-templates`, `charts`, `speckit-payin`). Libs, contratos, serviços e qualidade nascem quando forem usados.
- Q: Quais usuários de teste o realm `corp` tem? → A: Um por grupo: `teste-dev` (`payin-devs`), `teste-oncall` (`payin-devs` e `payin-oncall`), `teste-admin` (`platform-admins`). As senhas são geradas em `~/.payin/secrets/`.
- Q (decidida pelo agente, a partir da documentação do CE): O CE não dá administrador por grupo do OIDC nem desliga o login por senha por papel. Como atender "platform-admins como administradores" e "senha local desligada para não administradores"? → A: Os membros de `platform-admins` são pré-criados no GitLab como administradores e ligados à identidade do SSO no primeiro login, pelo e-mail. Quem tem identidade SSO não entra por senha. O root mantém a senha só como acesso de emergência.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ferramentas corporativas no ar com um comando (Priority: P1)

A pessoa operadora roda `task up:corp` e, além da borda e do Mailpit, sobem o GitLab (com Container
Registry, Package Registry e SSH), o Keycloak com banco próprio e o OpenBao. Cada um responde no
seu endereço corporativo por HTTPS válido. O OpenBao é inicializado uma única vez por um comando
próprio. Depois disso, ele abre sozinho a cada subida.

**Why this priority**: sem as ferramentas no ar não há o que configurar por código, e a F1.3 (cluster,
Argo CD, Runner) depende de GitLab e OpenBao.

**Independent Test**: com a feature 002 entregue, rodar `task up:corp`, `task vault:init` e conferir os
quatro endereços; `task down && task up:corp` e conferir o OpenBao aberto e os dados preservados.

**Acceptance Scenarios**:

1. **Given** segredos e CA criados, **When** a pessoa roda `task up:corp`, **Then** o comando termina
   com código 0 só quando GitLab, Keycloak, banco do Keycloak, OpenBao, borda e Mailpit estão prontos.
2. **Given** o plano no ar, **When** a pessoa acessa `https://gitlab.localtest.me/users/sign_in`,
   **Then** a resposta é `200`, sem `-k`.
3. **Given** o plano no ar, **When** a pessoa acessa `https://registry.localtest.me/v2/`, **Then** a
   resposta é `401` com o desafio de autenticação do GitLab, provando o Container Registry no ar.
4. **Given** o plano no ar, **When** a pessoa consulta
   `https://sso.localtest.me/realms/master/.well-known/openid-configuration`, **Then** o `issuer`
   começa com `https://sso.localtest.me/`, provando o proxy reverso confiável.
5. **Given** o plano no ar, **When** a pessoa abre uma conexão SSH em `127.0.0.1:2222`, **Then** o
   GitLab responde com o banner do SSH.
6. **Given** um OpenBao nunca inicializado, **When** a pessoa roda `task vault:init`, **Then** ele fica
   inicializado e aberto, e a chave de abertura e o token raiz ficam em `~/.payin/secrets/` com
   permissão 600, sem aparecer na saída.
7. **Given** o OpenBao já inicializado, **When** a pessoa roda `task vault:init` de novo, **Then** nada
   muda e o comando diz que ele já está inicializado.
8. **Given** o OpenBao inicializado, **When** a pessoa roda `task down && task up:corp`, **Then** o
   OpenBao está aberto (`Sealed false`) sem nenhum passo manual.
9. **Given** o plano no ar com dados, **When** a pessoa roda `task down && task up:corp`, **Then** os
   dados de GitLab, Keycloak e OpenBao continuam lá.

---

### User Story 2 - Configuração das ferramentas por código (Priority: P2)

A pessoa roda `task tofu:apply` e o OpenTofu cria, nas três ferramentas, o que as ADRs pedem:
realms, grupos, usuários de teste e clients no Keycloak; grupos, projetos e regras de branch no
GitLab; motores de segredo, login por OIDC e políticas no OpenBao. Rodar de novo não muda nada.

**Why this priority**: é o que torna o plano recriável. Sem isso, a configuração vira cliques que se
perdem no próximo `down:purge`.

**Independent Test**: com o plano no ar e o OpenBao inicializado, rodar `task tofu:apply` duas vezes e
conferir pela API de cada ferramenta o que foi criado; a segunda execução não muda nada.

**Acceptance Scenarios**:

1. **Given** o plano no ar e o OpenBao inicializado, **When** a pessoa roda `task tofu:apply`, **Then**
   os três módulos são aplicados em ordem e o comando termina com código 0.
2. **Given** o primeiro apply feito, **When** a pessoa roda `task tofu:apply` de novo, **Then** os três
   módulos informam que não há mudanças.
3. **Given** o apply feito, **When** a pessoa consulta
   `https://sso.localtest.me/realms/corp/.well-known/openid-configuration`, **Then** o `issuer` é
   `https://sso.localtest.me/realms/corp`.
4. **Given** o apply feito, **When** a pessoa lista pela API os grupos, usuários e clients do realm
   `corp` e os scopes do realm `payin`, **Then** eles batem com a lista da FR-010.
5. **Given** o apply feito, **When** a pessoa lista pela API os grupos e projetos do grupo `payin` no
   GitLab, **Then** eles batem com a FR-011, cada projeto tem a `main` protegida contra push direto e
   o merge configurado como squash.
6. **Given** o apply feito, **When** a pessoa consulta o OpenBao com o token raiz, **Then** existem o
   KV v2 em `kv/`, o `transit`, o login OIDC, o login Kubernetes declarado e os segredos dos clients
   em `kv/platform/<client>/`.
7. **Given** o estado do OpenTofu gravado, **When** a pessoa abre os arquivos de estado em
   `~/.payin/tofu/`, **Then** o conteúdo está criptografado e nenhum segredo aparece em texto puro.
8. **Given** o token de administração do GitLab ausente, **When** a pessoa roda `task tofu:apply`,
   **Then** o token é gerado antes do módulo do GitLab, gravado em `~/.payin/secrets/` com permissão
   600, e não aparece na saída.

---

### User Story 3 - Login único no GitLab e no OpenBao pelo Keycloak (Priority: P3)

Um usuário de `payin-devs` entra no GitLab clicando em "Keycloak", sem senha local. No primeiro
login, a conta do GitLab é criada. Um usuário de `platform-admins` entra como administrador. No
OpenBao, o login por OIDC dá a cada grupo a política certa.

**Why this priority**: é o critério de saída visível do bloco, mas depende das duas histórias anteriores.

**Independent Test**: com o apply feito, entrar no GitLab pelo navegador com `teste-dev` e com
`teste-admin`; entrar no OpenBao pelo CLI com OIDC; conferir permissões.

**Acceptance Scenarios**:

1. **Given** o apply feito, **When** `teste-dev` clica em "Keycloak" na tela de login do GitLab e
   entra com a senha do Keycloak, **Then** chega ao GitLab logado, com a conta criada nesse primeiro
   login, sem administrador.
2. **Given** `teste-dev` já entrou uma vez pelo SSO, **When** alguém tenta entrar no GitLab com o nome
   `teste-dev` e qualquer senha na tela de login local, **Then** o login é recusado.
3. **Given** o apply feito, **When** `teste-admin` entra no GitLab pelo SSO, **Then** a conta é de
   administrador e é a mesma pré-criada pelo apply (nenhuma conta duplicada).
4. **Given** o apply feito, **When** a pessoa entra no GitLab com `root` e a senha de
   `~/.payin/secrets/gitlab-root-password`, **Then** o login funciona (acesso de emergência).
5. **Given** o apply feito, **When** `teste-admin` faz login OIDC no OpenBao, **Then** recebe a
   política de administração; **When** `teste-dev` faz o mesmo, **Then** recebe só a política de
   leitura de `kv/dev/` e não consegue ler `kv/platform/`.
6. **Given** uma pessoa fora dos três grupos, **When** ela faz login OIDC no OpenBao, **Then** recebe
   só a política padrão, sem acesso a segredos.

---

### Edge Cases

- **Primeira subida do GitLab**: leva vários minutos. `task up:corp` espera até um limite maior que o
  da 002 e, se estourar, diz qual serviço não ficou pronto e deixa os contêineres para diagnóstico.
- **OpenBao não inicializado** no `task up:corp`: o plano sobe, e o comando termina com sucesso com um
  aviso para rodar `task vault:init`. Não é erro, porque é o estado natural da primeira subida.
- **OpenBao inicializado sem a chave de abertura no disco** (por exemplo, `~/.payin/secrets/` perdido):
  `task up:corp` termina com erro, dizendo que o cofre está fechado e que sem a chave só o
  `task down:purge` recupera.
- **`task vault:init` com o arquivo da chave já existindo e o OpenBao novo** (por exemplo, depois de
  apagar o volume à mão): recusa, sem sobrescrever a chave antiga, e explica o que fazer.
- **`task tofu:apply` com o OpenBao fechado ou não inicializado**: falha antes de aplicar qualquer
  módulo, dizendo o que rodar.
- **`task tofu:apply` com o plano parado**: falha antes de aplicar, dizendo para rodar `task up:corp`.
- **Frase do estado do OpenTofu diferente da usada antes**: o OpenTofu não lê o estado e o apply
  falha sem alterar nada.
- **Token de administração do GitLab vencido, revogado ou a menos de 30 dias de vencer**: o
  `task tofu:apply` gera outro e revoga o antigo.
- **Login SSO com o Keycloak fora do ar**: o GitLab mostra erro de login, e o root continua entrando
  por senha.
- **Usuário removido de `platform-admins` no código**: o próximo apply tira o administrador dele no
  GitLab.
- **Porta 2222 ocupada por outro processo**: `task up:corp` falha no pré-voo, como as portas 80 e 443.
- **`task down:purge` sem confirmação**: não apaga nada. Com confirmação, apaga os volumes do plano e
  move o estado do OpenTofu e as chaves do OpenBao para uma pasta de descarte datada, para que a
  próxima subida comece limpa sem perder nada por engano.
- **Memória do WSL insuficiente** para o GitLab: o contêiner pode reiniciar por falta de memória; o
  limite de cada serviço fica declarado, e a medição do bloco registra o consumo real.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `task up:corp` MUST subir, além da borda e do Mailpit da 002, o GitLab CE, o Keycloak,
  o PostgreSQL do Keycloak e o OpenBao, com as imagens fixadas na F1.0, e só terminar com sucesso
  quando todos estiverem prontos.
- **FR-002**: O GitLab MUST responder em `https://gitlab.localtest.me`, com o Container Registry em
  `https://registry.localtest.me`, o Package Registry ligado e o SSH em `127.0.0.1:2222`, conforme as
  [convenções §1](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/conventions.md#1-endereços-e-portas).
- **FR-003**: O GitLab MUST rodar com memória reduzida, conforme a
  [ADR-0005](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0005-scm-e-ci-com-gitlab.md):
  sem o Prometheus embutido e seus exporters, sem KAS e sem Pages, com menos workers.
- **FR-004**: O Keycloak MUST responder em `https://sso.localtest.me`, com banco PostgreSQL próprio,
  emitir URLs com esse endereço (proxy reverso confiável), e expor saúde e métricas só dentro da rede
  do plano.
- **FR-005**: O OpenBao MUST responder em `https://vault.localtest.me`, com armazenamento integrado
  (raft) em volume.
- **FR-006**: `task vault:init` MUST inicializar o OpenBao uma única vez, gravar a chave de abertura e
  o token raiz em `~/.payin/secrets/` (600) sem mostrá-los, e recusar sobrescrever arquivos existentes.
- **FR-007**: `task up:corp` MUST abrir o OpenBao automaticamente quando ele estiver inicializado e
  fechado. O README MUST dizer que guardar a chave de abertura no disco só é aceitável localmente.
- **FR-008**: As senhas iniciais (root do GitLab, admin e banco do Keycloak) e os segredos que os
  serviços leem MUST vir de `~/.payin/secrets/` e MUST NOT aparecer nas variáveis de ambiente dos
  contêineres nem no Git.
- **FR-009**: `task tofu:apply` MUST aplicar, em ordem, os módulos `tofu/keycloak`, `tofu/openbao` e
  `tofu/gitlab`, com o estado de cada um em `~/.payin/tofu/<módulo>/` criptografado com a frase de
  `~/.payin/secrets/tofu-state-passphrase`. Uma segunda execução MUST não ter mudanças.
- **FR-010**: O módulo do Keycloak MUST criar, conforme a
  [ADR-0011](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0011-identidade-com-keycloak.md):
  - realm `corp`, com os grupos `payin-devs`, `payin-oncall` e `platform-admins`;
  - os usuários `teste-dev`, `teste-oncall` e `teste-admin` nos grupos das Clarifications, com senhas
    de `~/.payin/secrets/`;
  - os clients `gitlab`, `openbao`, `argocd`, `signoz` e `grafana`, cada um com os grupos do usuário
    no token;
  - realm `payin`, com os scopes `payments:write`, `payments:read` e `refunds:write`.
- **FR-011**: O módulo do GitLab MUST criar, conforme a
  [ADR-0029](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0029-organizacao-de-repositorios.md):
  - o grupo `payin`, com os subgrupos `platform`, `contracts`, `libs`, `services` e `quality`;
  - os projetos `platform/gitops`, `platform/ci-templates`, `platform/charts` e
    `platform/speckit-payin`, cada um com `main` como branch padrão, `main` protegida contra push
    direto e force push, merge por MR e squash sempre.

  Os repositórios `architecture` e `platform/infra` ficam no GitHub e MUST NOT ser criados.
- **FR-012**: O token de administração usado pelo módulo do GitLab MUST ser gerado por comando, com
  validade limitada, gravado em `~/.payin/secrets/` (600), e regenerado quando faltar ou estiver perto
  de vencer.
- **FR-013**: O módulo do OpenBao MUST criar, conforme a
  [ADR-0013](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0013-segredos-com-openbao-e-external-secrets.md):
  - o KV v2 em `kv/`, com caminhos `kv/<ambiente>/<serviço>/<segredo>`;
  - o motor `transit`;
  - o login OIDC pelo realm `corp`, com uma política por grupo;
  - o login Kubernetes declarado e ainda sem configuração de cluster (ligado na F1.3);
  - os segredos dos cinco clients OIDC em `kv/platform/<client>/`.
- **FR-014**: O GitLab MUST oferecer login por OpenID Connect no realm `corp` e criar a conta no
  primeiro login.
- **FR-015**: Os membros de `platform-admins` MUST ser administradores no GitLab. Quem não está no
  grupo MUST NOT ser administrador.
- **FR-016**: Usuários com identidade SSO MUST NOT entrar no GitLab por senha local. O root MUST
  continuar entrando por senha, como acesso de emergência.
- **FR-017**: `task down:purge` MUST pedir confirmação explícita antes de apagar os volumes do plano.
  Com a confirmação, MUST mover o estado do OpenTofu e os segredos produzidos pelas ferramentas
  (chave e token do OpenBao, token do GitLab) para uma pasta de descarte datada em `~/.payin/`. As
  senhas geradas pelo `task secrets:init` continuam.
- **FR-018**: `task up:corp` MUST incluir a porta 2222 no pré-voo e os novos segredos na verificação
  de segredos.
- **FR-019**: Todas as portas novas MUST ser publicadas só em loopback, como na 002.
- **FR-020**: O README MUST listar a ordem dos comandos do bloco (incluindo `task vault:init` uma vez)
  e as entradas da pessoa (o login de teste no navegador).
- **FR-021**: A limitação de aprovação do GitLab CE MUST ficar registrada como nota datada na
  [ADR-0027](https://github.com/diogenesjcs/payin-architecture/blob/main/docs/adr/0027-ambientes-branching-e-promocao.md),
  e os novos segredos e caminhos MUST entrar nas convenções §5.

### Key Entities

- **Serviço corporativo**: nome, endereço, imagem fixada, volume, limite de memória, segredos lidos.
- **Segredo gerado**: criado pelo `task secrets:init` (senhas, segredos dos clients); nunca muda
  sozinho.
- **Segredo produzido**: criado por uma ferramenta (chave e token do OpenBao, token do GitLab);
  descartado pelo `task down:purge`.
- **Usuário de teste**: nome, e-mail, grupos; fonte única versionada, sem senha.
- **Módulo OpenTofu**: diretório, provider fixado, estado criptografado, ordem de aplicação.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `teste-dev` entra no GitLab pelo Keycloak, no navegador do Windows, sem senha local.
- **SC-002**: `task down && task up:corp && task tofu:apply` volta ao mesmo estado, com o OpenBao
  aberto e o apply sem mudanças, sem passos manuais.
- **SC-003**: Uma segunda execução de `task tofu:apply` informa "No changes" nos três módulos.
- **SC-004**: Com imagens baixadas e volumes existentes, `task up:corp` fica pronto em menos de 5
  minutos. A primeira subida, com volumes vazios, fica pronta em menos de 15 minutos.
- **SC-005**: A memória em repouso do plano corporativo inteiro é medida e registrada no fechamento.
  A meta é ficar abaixo de 5 GB de RSS.
- **SC-006**: `git ls-files` não lista nenhum segredo, chave ou estado do OpenTofu, e nenhum valor de
  segredo aparece no `docker inspect` dos contêineres nem na saída dos comandos.

## Assumptions

- A feature 002 está entregue: segredos, CA confiada na distro e no Windows, borda com os aliases dos
  hosts corporativos na rede `payin-corp`.
- A memória do WSL configurada na F0 (24 GB, ADR-0003) comporta o plano corporativo junto com o
  cluster da F1.3.
- Imagens e providers já estão fixados na F1.0. Componentes novos são fixados no plano.
- O GitLab CE 19.7 tem login por OIDC, criação de conta no primeiro login, ligação de conta por
  e-mail e a regra "sem senha para quem tem identidade SSO" no plano gratuito. Administrador por
  grupo do OIDC e aprovação obrigatória são pagos (documentação do GitLab, consultada em 2026-12-21).
- Os push mirrors do GitLab para o GitHub (ADR-0039) exigem criar repositórios no GitHub, o que
  precisa de aprovação. Eles vêm com o primeiro conteúdo de cada projeto, na F1.3 para o `gitops`.
- "Pipeline verde obrigatório" (ADR-0027) depende de cada projeto ter pipeline. A regra é ligada pelo
  bloco que traz o pipeline do projeto.
- Os clients `argocd`, `signoz` e `grafana` são declarados agora, mas só são usados quando as
  ferramentas chegarem. Os endereços de retorno deles seguem as convenções §1.
- Guardar a chave de abertura do OpenBao no disco é uma concessão do ambiente local (ADR-0013 fala de
  cofre; o lab não tem KMS).
