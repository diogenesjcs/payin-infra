#!/usr/bin/env bash
# task tofu:plan | tofu:apply: módulos OpenTofu do plano corporativo, em ordem (spec 003, FR-009;
# research R8), e o módulo cluster quando o cluster existe (spec 004, research R6).
# Uso: tofu.sh plan|apply [módulo...]   (sem módulos: todos). Estado criptografado em ~/.payin/tofu/<módulo>/; credenciais lidas dos arquivos
# de ~/.payin/secrets pelos próprios módulos; só a frase do estado passa por variável.
set -euo pipefail
umask 077  # estado e logs só do dono

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"
# shellcheck source=lib/openbao.sh
source "$REPO_ROOT/scripts/lib/openbao.sh"
# shellcheck source=lib/github.sh
source "$REPO_ROOT/scripts/lib/github.sh"
cd "$REPO_ROOT"

MODULES="keycloak openbao gitlab"

cluster_exists() {
  kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"
}

# CA da API do cluster atual (pública), para o auth Kubernetes do OpenBao.
cluster_ca() {
  kubectl config view --raw -o \
    jsonpath="{.clusters[?(@.name==\"$KUBE_CONTEXT\")].cluster.certificate-authority-data}" | base64 -d
}

prereqs() {
  section "pré-requisitos"
  local running st
  if [ -s "$SECRETS_DIR/tofu-state-passphrase" ]; then ok "frase do estado" "presente"
  else fail "segredo tofu-state-passphrase" "ausente — rode task secrets:init"; fi

  running="$(docker compose ps --status running --services 2>/dev/null | grep -cxE 'gitlab|keycloak|openbao' || true)"
  if [ "$running" -eq 3 ]; then ok "plano corporativo" "no ar"
  else fail "plano corporativo" "parado — rode task up:corp"; fi

  if ! st="$(bao_seal_status 2>/dev/null)"; then
    fail "OpenBao" "não responde — rode task up:corp"
  elif [ "$(jq -r .initialized <<<"$st")" != true ]; then
    fail "OpenBao" "não inicializado — rode task vault:init"
  elif [ "$(jq -r .sealed <<<"$st")" = true ]; then
    fail "OpenBao" "fechado — rode task up:corp"
  else
    ok "OpenBao" "aberto"
  fi

  if [ "$OUT_FAILED" -gt 0 ]; then summary || true; exit 1; fi
}

run_module() {
  local cmd="$1" m="$2" dir="$TOFU_DIR/$2" log
  [ -d "$TOFU_DIR" ] || (umask 077 && mkdir -p "$TOFU_DIR")
  chmod 700 "$TOFU_DIR"
  [ -d "$dir" ] || (umask 077 && mkdir "$dir")
  log="$dir/last-$cmd.log"

  if ! tofu -chdir="tofu/$m" init -input=false -no-color \
      -backend-config="path=$dir/terraform.tfstate" > "$log" 2>&1; then
    fail "$m" "init falhou:"; tail -20 "$log"; return 1
  fi
  local args=(-input=false -no-color)
  [ "$cmd" = apply ] && args+=(-auto-approve)
  # Puma do GitLab roda com 4 threads; criar projetos em paralelo ocupa todas e o hook pre-receive
  # do commit do README não consegue chamar a API interna (projeto nasce vazio).
  [ "$m" = gitlab ] && args+=(-parallelism=2)
  # task data:rotate: troca uma senha de dados (spec 005, research R3).
  [ "$cmd" = apply ] && [ "$m" = openbao ] && [ -n "${TOFU_REPLACE:-}" ] && args+=("-replace=$TOFU_REPLACE")
  if ! tofu -chdir="tofu/$m" "$cmd" "${args[@]}" >> "$log" 2>&1; then
    fail "$m" "$cmd falhou:"; grep -E '^(Error|│)' "$log" | tail -30; return 1
  fi
  local msg="No changes" rc=0
  grep -q 'No changes\.' "$log" || msg="$(grep -oE 'Apply complete! .*|Plan: .*' "$log" | tail -1)"
  # O provider do GitLab omite valores falsos na criação de gitlab_application_settings (só os
  # envia na atualização): se o apply deixou diferença, um segundo passe converge.
  if [ "$cmd" = apply ] && [ "$m" = gitlab ]; then
    tofu -chdir="tofu/$m" plan -detailed-exitcode -input=false -no-color -parallelism=2 >> "$log" 2>&1 || rc=$?
    if [ "$rc" -eq 2 ]; then
      if ! tofu -chdir="tofu/$m" apply "${args[@]}" >> "$log" 2>&1; then
        fail "$m" "segundo passe falhou:"; grep -E '^(Error|│)' "$log" | tail -30; return 1
      fi
      msg="$msg (+ segundo passe: $(grep -oE 'Apply complete! .*' "$log" | tail -1))"
    elif [ "$rc" -ne 0 ]; then
      fail "$m" "plan de conferência falhou:"; grep -E '^(Error|│)' "$log" | tail -30; return 1
    fi
  fi
  ok "$m" "$msg"
}

# Espelho e import só dos projetos cujo repositório existe no GitHub (spec 004, R9; spec 007). Sem
# resposta do GitHub não aplica nada: os espelhos sumiriam do estado.
github_vars() {
  local r rc repos=()
  for r in $(github_mirror_repos); do
    rc=0; github_repo_exists "$r" || rc=$?
    case "$rc" in
      0) repos+=("$r") ;;
      1) ok "$r" "não existe no GitHub: sem espelho" ;;
      *) fail "$r" "GitHub não respondeu; nada aplicado no gitlab"; return 1 ;;
    esac
  done
  TF_VAR_github_owner="$(github_owner)"
  TF_VAR_github_repos="$(jq -nc '$ARGS.positional' --args "${repos[@]}")"
  TF_VAR_github_host_keys="$(curl -sS --fail --max-time 10 https://api.github.com/meta | jq -c '.ssh_keys')" \
    || { fail "GitHub" "sem as chaves SSH de api.github.com/meta"; return 1; }
  export TF_VAR_github_owner TF_VAR_github_repos TF_VAR_github_host_keys
  ok "espelhos" "${repos[*]:-nenhum}"
}

main() {
  local cmd="$1" m modules
  shift
  modules="${*:-$MODULES}"
  if [ $# -eq 0 ] && cluster_exists; then modules="$modules cluster"; fi
  prereqs
  TF_VAR_state_passphrase="$(cat "$SECRETS_DIR/tofu-state-passphrase")"
  export TF_VAR_state_passphrase
  for m in $modules; do
    if [ "$m" = gitlab ]; then
      "$REPO_ROOT/scripts/gitlab-token.sh" ensure
      github_vars || { summary || true; exit 1; }
    fi
    if [ "$m" = cluster ]; then
      TF_VAR_kubernetes_ca_pem="$(cluster_ca)" || true
      [ -n "${TF_VAR_kubernetes_ca_pem:-}" ] || { fail cluster "sem CA do contexto $KUBE_CONTEXT no kubeconfig"; summary || true; exit 1; }
      export TF_VAR_kubernetes_ca_pem
    fi
    section "tofu $cmd: $m"
    run_module "$cmd" "$m" || { summary || true; exit 1; }
  done
  summary
}

case "${1:-}" in
  plan|apply) main "$@" ;;
  *) die "uso: $0 plan|apply [módulo...]" ;;
esac
