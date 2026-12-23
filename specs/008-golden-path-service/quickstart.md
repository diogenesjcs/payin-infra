# Quickstart: Do git init ao hml

```bash
task service:new NAME=exemplo TEAM=plataforma   # US3-1
task service:new NAME=Exemplo_1 TEAM=x          # US3-2: recusa antes de agir
task golden:hello ENV=dev                       # US2-3, US2-4
task golden:hello ENV=hml

# SC-002: o mesmo digest
for e in dev hml; do kubectl -n payin-$e get deploy hello-kotlin -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'; done
```
