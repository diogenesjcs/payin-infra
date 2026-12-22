# Quickstart: Cluster local com GitOps e fechamento da F1

**Feature**: [spec.md](spec.md) · **Contrato**: [contracts/cli.md](contracts/cli.md)

Pré-requisito: F1.2 entregue (`task up:corp`, `task vault:init`, `task tofu:apply` feitos).

```bash
task up                                    # plano corporativo + cluster
task github:mirror && task tofu:apply      # depois de criado o payin-gitops
```

Atalhos usados abaixo: `K="kubectl --context kind-payin"`, `B="bao"` com `BAO_ADDR` e o token raiz.

## US1: cluster no ar

| Cenário | Comando | Esperado |
|---|---|---|
| US1-1 | `time task up; echo "exit=$?"` | `exit=0` |
| US1-1 nós | `$K get nodes --no-headers \| awk '{print $2}' \| sort \| uniq -c` | `3 Ready` |
| US1-2 | `curl -sS -o /dev/null -w '%{http_code}\n' https://argocd.localtest.me` (WSL) e `curl.exe --ssl-no-revoke ...` (Windows) | `200` nos dois |
| US1-2 emissor | `echo \| openssl s_client -connect 127.0.0.1:443 -servername argocd.localtest.me 2>/dev/null \| openssl x509 -noout -issuer` | emissor da CA local |
| US1-3 | `$K run t --rm -i --restart=Never --image=curlimages/curl:8.24.0 -- -sk -o /dev/null -w '%{http_code} %{remote_ip}\n' https://gitlab.localtest.me/-/health` | `200` e o IP do Traefik na rede `kind` (a imagem não traz a CA local; a confiança na CA é provada pelo Argo CD lendo o `gitops` e pelo External Secrets lendo o OpenBao) |
| US1-4 | `docker ps --filter name=payin- --format '{{.Names}} {{.Ports}}' \| grep -v corp` | só `127.0.0.1:8443` e `127.0.0.1:6443` |
| US1-5 | `task down && time task up` | mesmo cluster (idade dos nós mantida), < 5 min |
| US1-6 | `task cluster:stop && task up:corp && $K get nodes` | corp no ar; `kubectl` sem conexão |
| Porta ocupada (borda) | `python3 -m http.server 8443 --bind 127.0.0.1 & task cluster:recreate` | ✘ no pré-voo, cluster não criado |

## US2: GitOps e SSO

| Cenário | Comando | Esperado |
|---|---|---|
| US2-1 | `argocd app list --core \| awk 'NR>1 {print $5, $6}' \| sort \| uniq -c` | todas `Synced Healthy` |
| US2-2 | MR no `gitops` mudando um rótulo de `environments/payin-dev`; merge; `$K get ns payin-dev --show-labels` em até 5 min | rótulo novo |
| US2-3 | `$K -n payin-dev delete resourcequota payin-dev; sleep 60; $K -n payin-dev get resourcequota` | recriada |
| US2-4 | navegador: `teste-admin` e `teste-dev` pelo Keycloak em `https://argocd.localtest.me` | admin; só leitura |
| US2-5 | `$K -n argocd get cm argocd-cm -o jsonpath='{.data.admin\.enabled}'` | `false` |

## US3: segredos e ambientes

| Cenário | Comando | Esperado |
|---|---|---|
| US3-1 | `$B kv put kv/dev/exemplo value=um; $K -n payin-dev get externalsecret exemplo` | `SecretSynced` |
| US3-1 valor | `$K -n payin-dev get secret exemplo -o jsonpath='{.data.value}' \| base64 -d` | `um` |
| US3-2 | `$B kv put kv/dev/exemplo value=dois`; esperar o intervalo; repetir o anterior | `dois` |
| US3-3 | aplicar um `ExternalSecret` em `payin-dev` apontando para `kv/platform/ca` | não sincroniza (permissão ou store recusado) |
| US3-4 | pod em `payin-dev` faz `wget -T 3` num pod de `payin-hml` | tempo esgotado |
| US3-4 DNS | o mesmo pod faz `nslookup kubernetes.default` | resolve |
| US3-5 | `$K get resourcequota,limitrange -n payin-dev -n payin-hml` | um de cada por namespace |

## US4: Runner

| Cenário | Comando | Esperado |
|---|---|---|
| US4-1 | `curl -s -H "PRIVATE-TOKEN: $(cat ~/.payin/secrets/gitlab-admin-token)" https://gitlab.localtest.me/api/v4/runners/all \| jq -r '.[]\|.status'` | `online` |
| US4-2 | disparar pipeline em `ci-templates`; `$K -n gitlab-runner get pods -w` | pod do job aparece e some; pipeline `success` |
| US4-3 | `git -C ~/src/payin-infra grep -n "$(bao kv get -field=value kv/platform/gitlab-runner/token)"` | nada |

## US5: espelho

| Cenário | Comando | Esperado |
|---|---|---|
| US5-1 | merge no `gitops`; `git ls-remote https://github.com/<dono>/payin-gitops main` | mesmo SHA do GitLab em até 5 min |
| US5-2 | `gh repo deploy-key list -R <dono>/payin-gitops` | uma chave, `read-write` |
| US5-3 | coberto pelo US6-3 | `gitops` volta com o conteúdo do GitHub |

## US6: recriação e fechamento

| Cenário | Comando | Esperado |
|---|---|---|
| US6-1 | `time CONFIRM=payin-cluster task cluster:recreate` | < 15 min, todas `Synced Healthy` |
| US6-2 | durante o anterior, laço de `curl` em `https://gitlab.localtest.me/users/sign_in` | sempre `200` (o `/-/health` só responde 200 a IPs de monitoramento) |
| US6-3 | com aprovação: `CONFIRM=payin-corp task down:purge && time (task up && task vault:init && task tofu:apply && task cluster:up)` | tudo de volta; `gitops` com o conteúdo do GitHub |
| SC-005 | `docker stats --no-stream` dos contêineres `payin-*` | registrado no roadmap |
| SC-006 | `git ls-files`, `docker inspect`, saídas, `gitops` | nenhum valor de segredo |
