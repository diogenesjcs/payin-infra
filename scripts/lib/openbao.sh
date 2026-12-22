# Acesso ao OpenBao pela API HTTP, pela borda (spec 003, research R7).
# Valores de chave e token só passam por arquivo ou entrada padrão, nunca por argumento.
BAO_URL="https://vault.localtest.me"
BAO_UNSEAL_KEY_FILE="$SECRETS_DIR/openbao-unseal-key"
BAO_ROOT_TOKEN_FILE="$SECRETS_DIR/openbao-root-token"

# Imprime o JSON de /v1/sys/seal-status; falha se o OpenBao não responder.
bao_seal_status() {
  curl -sS --fail --max-time 10 "$BAO_URL/v1/sys/seal-status"
}

# Abre o cofre com a chave do arquivo; devolve 0 se ficou aberto.
bao_unseal() {
  jq -Rn --rawfile k "$BAO_UNSEAL_KEY_FILE" '{key: ($k | rtrimstr("\n"))}' \
    | curl -sS --fail --max-time 10 -X PUT --data @- "$BAO_URL/v1/sys/unseal" \
    | jq -e '.sealed == false' >/dev/null
}
