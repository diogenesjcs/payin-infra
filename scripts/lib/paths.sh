# Caminhos da estação (convenções §5), fonte única para os scripts.
# Uso: REPO_ROOT definido antes; source scripts/lib/paths.sh
PAYIN_HOME="$HOME/.payin"
SECRETS_DIR="$PAYIN_HOME/secrets"
CA_DIR="$PAYIN_HOME/ca"
CA_CERT="$CA_DIR/rootCA.pem"
CA_KEY="$CA_DIR/rootCA-key.pem"
EDGE_CERT_DIR="$CA_DIR/edge"
EDGE_CERT="$EDGE_CERT_DIR/cert.pem"
EDGE_KEY="$EDGE_CERT_DIR/key.pem"
SECRETS_LIST="$REPO_ROOT/config/secrets.list"

# O mkcert usa CAROOT para achar (ou criar) a CA.
export CAROOT="$CA_DIR"

# Nomes de config/secrets.list, sem comentários nem linhas vazias.
secret_names() {
  grep -vE '^[[:space:]]*(#|$)' "$SECRETS_LIST" | tr -d ' \t\r' | grep -v '^$'
}

# Estado do OpenTofu e descarte do down:purge (spec 003, research R8 e R15).
TOFU_DIR="$PAYIN_HOME/tofu"
PURGED_DIR="$PAYIN_HOME/purged"

# Segredos produzidos pelas ferramentas, fora de config/secrets.list (spec 003, research R2).
PRODUCED_SECRETS="openbao-unseal-key openbao-root-token gitlab-admin-token"

# Cluster local (spec 004, research R2 e R11).
CLUSTER_NAME="payin"
KUBE_CONTEXT="kind-$CLUSTER_NAME"
CLUSTER_NODES="$CLUSTER_NAME-control-plane $CLUSTER_NAME-worker $CLUSTER_NAME-worker2"
CLUSTER_EDGE_PORT=8443
CLUSTER_API_PORT=6443
CLUSTER_WAIT_TIMEOUT="${CLUSTER_WAIT_TIMEOUT:-900}"
