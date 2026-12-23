#!/usr/bin/env bash
# task ca:init | ca:trust-windows | ca:untrust-windows
# CA local com mkcert em ~/.payin/ca/ (ADR-0010). Contrato: specs/002-corp-edge/contracts/cli.md
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/output.sh
source "$REPO_ROOT/scripts/lib/output.sh"
# shellcheck source=lib/paths.sh
source "$REPO_ROOT/scripts/lib/paths.sh"

CERTUTIL=/mnt/c/Windows/System32/certutil.exe
SYSTEM_BUNDLE=/etc/ssl/certs/ca-certificates.crt

ca_serial() {
  openssl x509 -in "$CA_CERT" -noout -serial | cut -d= -f2
}

distro_trusts_ca() {
  openssl verify -CAfile "$SYSTEM_BUNDLE" "$CA_CERT" >/dev/null 2>&1
}

# O JDK do mise tem repositório próprio de CAs; Gradle e serviços locais falam com o GitLab e o
# Keycloak (spec 008, FR-008). Refeito quando o JDK muda de versão: basta repetir o task ca:init.
jdk_trust_ca() {
  local home
  home="$(mise where java 2>/dev/null || true)"
  if [ -z "$home" ]; then ok "confiança no JDK" "JDK não instalado (rode task tools e repita)"; return; fi
  if keytool -list -cacerts -storepass changeit -alias payin-ca 2>/dev/null | grep -q trustedCertEntry \
      && [ "$(keytool -exportcert -rfc -cacerts -storepass changeit -alias payin-ca 2>/dev/null | openssl x509 -noout -serial | cut -d= -f2)" = "$(ca_serial)" ]; then
    ok "confiança no JDK" "já confia na CA"
    return
  fi
  keytool -delete -cacerts -storepass changeit -alias payin-ca >/dev/null 2>&1 || true
  if keytool -importcert -noprompt -cacerts -storepass changeit -alias payin-ca -file "$CA_CERT" >/dev/null 2>&1; then
    ok "confiança no JDK" "CA instalada em $home"
  else fail "confiança no JDK" "keytool falhou em $home"; fi
}

cmd_init() {
  command -v mkcert >/dev/null 2>&1 || die "mkcert não encontrado (rode task tools)"
  section "CA local"
  mkdir -p "$PAYIN_HOME"
  [ -d "$CA_DIR" ] || (umask 077 && mkdir "$CA_DIR")
  chmod 700 "$CA_DIR"

  local existed=0
  if [ -f "$CA_CERT" ] && [ -f "$CA_KEY" ]; then existed=1; fi

  if [ "$existed" -eq 1 ] && distro_trusts_ca; then
    ok "CA" "existente em $CA_DIR (não recriada)"
    ok "confiança na distro" "já confia na CA"
  else
    step "criando ou instalando a CA no repositório do sistema (usa sudo)"
    # Cria a CA se faltar e instala só no repositório do sistema: nada de truststore
    # do Java nem NSS (research R2).
    TRUST_STORES=system mkcert -install
    [ -f "$CA_CERT" ] || die "mkcert não criou a CA em $CA_DIR"
    if [ "$existed" -eq 1 ]; then ok "CA" "existente em $CA_DIR (não recriada)"; else ok "CA" "criada em $CA_DIR"; fi
    if distro_trusts_ca; then
      ok "confiança na distro" "CA instalada"
    else
      fail "confiança na distro" "a CA não aparece em $SYSTEM_BUNDLE"
    fi
  fi
  chmod 600 "$CA_KEY"
  chmod 644 "$CA_CERT"
  jdk_trust_ca
  summary
}

# Copia a raiz para a pasta temporária do Windows e devolve o caminho Windows.
win_copy_ca() {
  local wintemp
  wintemp="$(cmd.exe /c 'echo %TEMP%' 2>/dev/null | tr -d '\r')"
  [ -n "$wintemp" ] || die "não foi possível ler %TEMP% do Windows (interop desligado?)"
  cp "$CA_CERT" "$(wslpath -u "$wintemp")/payin-rootCA.pem"
  printf '%s\\payin-rootCA.pem' "$wintemp"
}

win_has_ca() {
  "$CERTUTIL" -user -store Root "$1" >/dev/null 2>&1
}

cmd_trust_windows() {
  [ -f "$CA_CERT" ] || die "CA local ausente — rode task ca:init"
  [ -x "$CERTUTIL" ] || die "certutil.exe indisponível (interop do WSL desligado?)"
  local serial winpath
  serial="$(ca_serial)"
  section "Windows (usuário atual)"
  if win_has_ca "$serial"; then
    ok "Raízes confiáveis" "CA já presente (serial $serial)"
  else
    step "o Windows vai pedir confirmação para confiar na CA local"
    winpath="$(win_copy_ca)"
    "$CERTUTIL" -user -addstore Root "$winpath" >/dev/null 2>&1 || true
    rm -f "$(wslpath -u "$winpath")"
    if win_has_ca "$serial"; then
      ok "Raízes confiáveis" "CA adicionada (serial $serial)"
    else
      fail "Raízes confiáveis" "CA não adicionada (confirmação recusada?)"
    fi
  fi
  summary
}

cmd_untrust_windows() {
  [ -f "$CA_CERT" ] || die "CA local ausente — nada a remover"
  [ -x "$CERTUTIL" ] || die "certutil.exe indisponível (interop do WSL desligado?)"
  local serial
  serial="$(ca_serial)"
  section "Windows (usuário atual)"
  if ! win_has_ca "$serial"; then
    ok "Raízes confiáveis" "CA não está presente"
  else
    step "o Windows pode pedir confirmação para remover a CA local"
    "$CERTUTIL" -user -delstore Root "$serial" >/dev/null 2>&1 || true
    if win_has_ca "$serial"; then
      fail "Raízes confiáveis" "CA continua presente (remoção recusada?)"
    else
      ok "Raízes confiáveis" "CA removida; a CA em $CA_DIR continua"
    fi
  fi
  summary
}

case "${1:-}" in
  init) cmd_init ;;
  trust-windows) cmd_trust_windows ;;
  untrust-windows) cmd_untrust_windows ;;
  *) die "uso: $0 init|trust-windows|untrust-windows" ;;
esac
