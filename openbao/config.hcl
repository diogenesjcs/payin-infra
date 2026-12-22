# OpenBao do plano corporativo (ADR-0013; spec 003, research R7).
# TLS terminado na borda (ADR-0037); dentro da rede payin-corp o listener é HTTP.
ui            = true
disable_mlock = true # recomendado com armazenamento integrado (raft)

api_addr     = "https://vault.localtest.me"
cluster_addr = "http://openbao:8201"

storage "raft" {
  path    = "/openbao/file"
  node_id = "openbao-1"
}

listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_disable = true
}
