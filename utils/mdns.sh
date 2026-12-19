mdns_check() {
  if ! command -v "$MDNS_TOOL" >/dev/null; then
    printf 'Missing command: %s\n' "$MDNS_TOOL" >&2
    return 1
  fi
}

mdns_hosts() {
  awk '
    NF != 2 || $1 !~ /^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+$/ { next }
    {
      split($1, octets, "[.]")
      for (i = 1; i <= 4; i++)
        if (octets[i] > 255 || octets[i] ~ /^0[0-9]/) next
      sub(/[.]$/, "", $2)
      if (tolower($2) ~ /^[[:alnum:]_-][[:alnum:]_.-]*[.]local$/ && !seen[$1]++)
        print $1 "\t" $2
    }
  '
}

mdns_neighbors() {
  local ip
  local -a addresses
  addresses=()
  while IFS=$'\t' read -r ip _; do
    [ -n "$ip" ] || continue
    addresses+=("$ip")
  done <<<"$1"
  network_neighbors_records "${addresses[@]}"
}

mdns_print() {
  local ip fingerprint host hostname
  [ -n "$2" ] || return 0
  table_reset
  table_set_headers HOST MDNS
  while IFS=$'\t' read -r ip fingerprint _; do
    [ -n "$ip" ] || continue
    hostname=$(awk -v ip="$ip" '$1 == ip { print $2; exit }' <<<"$1")
    [ -n "$hostname" ] || continue
    host=""
    if [ -r "$STRAND_HOSTS_FILE" ]; then
      host=$(host_alias_for_fingerprint "$fingerprint" || true)
    fi
    table_add_row "${host:-$ip}" "$hostname"
  done <<<"$2"
  table_print
}
