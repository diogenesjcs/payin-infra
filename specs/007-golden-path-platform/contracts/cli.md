# Contrato: alvos `task` da feature 007

| Alvo | Efeito | Idempotência | Código de saída |
|---|---|---|---|
| `task tools` (muda) | Também liga as versões fixadas a toda a distro | Pula o link existente | 0 se instalado |
| `task cluster:up` (muda) | Traefik com alias `registry.localtest.me` na rede `kind` | Reconecta só se faltar o alias | Como na F1.3 |
| `task tofu:apply` (muda) | Projetos, runner, tokens e variáveis | "No changes" na segunda execução | Como na F1.2 |
| `task github:mirror` (muda) | Registra a chave de cada espelho cujo repositório existe no GitHub | Pode repetir | 0 se todos os existentes estão ligados |
| `task golden:check` | Prova runners, registry, templates, chart e preset | Só leitura, exceto um pod temporário | 0 só se tudo passar |
