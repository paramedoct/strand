mdns_check() {
  if ! command -v "$MDNS_TOOL" >/dev/null; then
    printf 'Missing command: %s\n' "$MDNS_TOOL" >&2
    return 1
  fi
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
