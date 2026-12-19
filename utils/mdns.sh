mdns_check() {
  if ! command -v "$MDNS_TOOL" >/dev/null; then
    printf 'Missing command: %s\n' "$MDNS_TOOL" >&2
    return 1
  fi
}

mdns_hosts() {
  awk '
    NF != 2 { next }
    {
      sub(/[.]$/, "", $2)
      key = tolower($2)
      if (key !~ /^[[:alnum:]_-][[:alnum:]_.-]*[.]local$/) next
      if ($1 != "-") {
        if ($1 !~ /^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+$/) next
        split($1, octets, "[.]")
        for (i = 1; i <= 4; i++)
          if (octets[i] > 255 || octets[i] ~ /^0[0-9]/) next
        addresses[key] = addresses[key] " " $1
      }
      if (!seen[key]++) names[++count] = $2
    }
    END {
      for (i = 1; i <= count; i++) {
        n = split(addresses[tolower(names[i])], ips, " ")
        if (!n) print "-\t" names[i]
        for (j = 1; j <= n; j++)
          if (!printed[ips[j]]++) print ips[j] "\t" names[i]
      }
    }
  '
}

mdns_alias() {
  [ -r "$STRAND_HOSTS_FILE" ] || return 0
  awk -v ip="$1" -v hostname="$2" '
    ip != "-" && $3 == ip && alias == "" { alias = $1 }
    {
      sub(/[.]$/, "", $3)
      if (tolower($3) == tolower(hostname)) {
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
