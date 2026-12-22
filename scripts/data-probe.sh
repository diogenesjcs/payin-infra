#!/usr/bin/env bash
# task data:probe ENV=dev|hml: prova ponta a ponta dos dados de um ambiente (spec 005, FR-010;
# research R9; contrato em contracts/cli.md). Constrói a imagem, carrega no kind, roda o Job,
# mostra o resultado e apaga o Job. Código 0 só se todos os passos passarem.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
cd "$REPO_ROOT"

ENV_NAME="${1:-}"
case "$ENV_NAME" in
  dev|hml) ;;
  *) echo "uso: task data:probe ENV=dev|hml" >&2; exit 2 ;;
esac
NS="payin-$ENV_NAME"
DIR=tests/data-probe
k() { kubectl --context "$KUBE_CONTEXT" "$@"; }

section "prova dos dados em $NS"
# Tag pelo conteúdo: imagem nova a cada mudança, sem depender de registry.
tag="$(cat "$DIR"/go.mod "$DIR"/go.sum "$DIR"/main.go "$DIR"/Dockerfile | sha256sum | cut -c1-12)"
image="payin-data-probe:$tag"
if docker image inspect "$image" >/dev/null 2>&1; then ok "imagem" "$image (já construída)"
elif docker build -q -t "$image" "$DIR" >/dev/null; then ok "imagem" "$image"
else fail "imagem" "docker build falhou"; summary || true; exit 1; fi

if kind load docker-image "$image" --name "$CLUSTER_NAME" >/dev/null 2>&1; then ok "kind load" "$CLUSTER_NAME"
else fail "kind load" "falhou (cluster no ar?)"; summary || true; exit 1; fi

k -n "$NS" delete job data-probe --ignore-not-found --wait=true >/dev/null
sed -e "s|@NS@|$NS|" -e "s|@IMAGE@|$image|" "$DIR/job.yaml" | k apply -f - >/dev/null

# Espera terminar (sucesso ou falha) até o activeDeadlineSeconds do Job.
for _ in $(seq 1 100); do
  st="$(k -n "$NS" get job data-probe -o jsonpath='{.status.succeeded}/{.status.failed}')"
  [ "$st" != "/" ] && break
  sleep 2
done
echo
k -n "$NS" logs job/data-probe 2>/dev/null || true
echo
st="$(k -n "$NS" get job data-probe -o jsonpath='{.status.succeeded}')"
k -n "$NS" delete job data-probe --wait=false >/dev/null
if [ "$st" = 1 ]; then ok "prova em $NS" "passou"; else fail "prova em $NS" "falhou"; fi
summary
