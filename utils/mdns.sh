mdns_check() {
  if ! command -v "$MDNS_TOOL" >/dev/null; then
    printf 'Missing command: %s\n' "$MDNS_TOOL" >&2
    return 1
  fi
}

mdns_local() {
  local gateway iface me subnet_cidr record hostname
  IFS=$'\t' read -r gateway iface me subnet_cidr <<<"$(network_inspect)"
  if [ -z "$iface" ] || [ -z "$me" ]; then
    echo "Cannot determine local interface and address." >&2
    return 1
  fi
  record=$(mdns_reverse "$me" | mdns_hosts "$me")
  hostname=${record#*$'\t'}
  if [ "$hostname" != "-" ]; then
    me="$me ($hostname)"
  fi
  pair_reset
  pair_add "time" "$(date '+%Y-%m-%d %H:%M:%S %Z')"
  pair_add "iface" "$iface"
  pair_add "me" "$me"
  pair_add "gateway" "$gateway"
  pair_add "subnet" "$subnet_cidr"
  pair_print
}

mdns_hosts() {
  awk -v addresses="$1" '
    BEGIN { count = split(addresses, ips, "\n") }
    NF == 2 {
      sub(/[.]$/, "", $2)
      if (tolower($2) ~ /^[[:alnum:]_-][[:alnum:]_.-]*[.]local$/ && !names[$1])
        names[$1] = $2
    }
    END {
      for (i = 1; i <= count; i++) {
        ip = ips[i]
        if (!seen[ip]++) print ip "\t" (names[ip] ? names[ip] : "-")
      }
    }
  '
}

mdns_alias() {
  [ -r "$STRAND_HOSTS_FILE" ] || return 0
  awk -v ip="$1" -v hostname="$2" '
    $3 == ip && alias == "" { alias = $1 }
    {
      sub(/[.]$/, "", $3)
      if (hostname != "-" && tolower($3) == tolower(hostname)) {
        alias = $1
        exit
      }
    }
    END { if (alias != "") print alias }
  ' "$STRAND_HOSTS_FILE"
}

mdns_print() {
  local ip hostname host
  [ -n "$1" ] || return 0
  table_reset
  table_set_headers HOST MDNS
  while IFS=$'\t' read -r ip hostname; do
    host=$(mdns_alias "$ip" "$hostname")
    table_add_row "${host:-$ip}" "$hostname"
  done <<<"$1"
  table_print
}
