# Quickstart: Peças do golden path

```bash
task golden:check                       # SC-002: tudo ✔, código 0
bash tests/run.sh                       # no ci-templates: US1-1 a US1-5 e regras de versão
task tofu:apply && task tofu:apply      # FR-013: segunda execução "No changes"
cd ~ && jq --version && java -version   # US5
```

- US2-1: o pipeline do `ci-templates` tem um job com a tag `integration` que sobe um contêiner, e um job comum que
  confirma que não há Docker.
- US2-2: teste do Gitleaks com um segredo fictício no `ci-templates`.
- US2-3 e US2-4: provados por inteiro na F3.2, com o `hello-kotlin`.
- US3-1 e US3-2: testes de renderização no pipeline do `charts`. US3-3: serviço de prova no `gitops`.
- US4: `golden:check` instala o preset num repositório temporário e resolve cada template.
