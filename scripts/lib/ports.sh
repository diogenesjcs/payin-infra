# Leitura das portas em escuta no Windows (netstat.exe pelo interop) e na distro (ss).
# Uso: source scripts/lib/ports.sh; ports_scan; port_busy 443
# Somente leitura.

NETSTAT=/mnt/c/Windows/System32/netstat.exe
PORTS_WIN=""      # linhas "porta pid" das portas em escuta no Windows
PORTS_WIN_OK=0    # 1 se o netstat.exe respondeu
PORTS_DISTRO=""   # portas em escuta na distro, uma por linha

# Converte a saída do netstat.exe em "porta pid" das portas em escuta. Usa o endereço
# remoto ":0", que independe do idioma do Windows (que traduz LISTENING).
parse_netstat() {
  tr -d '\r' | awk '$1 ~ /^TCP/ && $3 ~ /:0$/ { n = split($2, a, ":"); print a[n], $NF }'
}

ports_scan() {
  local raw=""
  PORTS_WIN="" PORTS_WIN_OK=0
  if [ -x "$NETSTAT" ] && raw="$({ "$NETSTAT" -ano -p TCP && "$NETSTAT" -ano -p TCPv6; } 2>/dev/null)"; then
    PORTS_WIN_OK=1
    PORTS_WIN="$(parse_netstat <<<"$raw")"
  fi
  PORTS_DISTRO="$(ss -ltnH 2>/dev/null | awk '{ n = split($4, a, ":"); print a[n] }')"
}

# Imprime onde a porta está ocupada ("distro", "windows, PID n" ou os dois); vazio se livre.
# Requer ports_scan antes.
port_busy() {
  local p="$1" busy="" pid
  if grep -qx "$p" <<<"$PORTS_DISTRO"; then busy="distro"; fi
  if [ "$PORTS_WIN_OK" -eq 1 ]; then
    pid="$(awk -v p="$p" '$1 == p { print $2; exit }' <<<"$PORTS_WIN")"
    if [ -n "$pid" ]; then busy="${busy:+$busy, }windows, PID $pid"; fi
  fi
  printf '%s' "$busy"
}
