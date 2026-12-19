mdns_check() {
  if ! command -v "$MDNS_TOOL" >/dev/null; then
    printf 'Missing command: %s\n' "$MDNS_TOOL" >&2
    return 1
  fi
}

mdns_lookup() (
  local dir pid line answer remaining
  dir=$(mktemp -d) || return 1
  trap 'rm -f "$dir/reply"; rmdir "$dir"' EXIT
  mkfifo "$dir/reply" || return 1
  mdns_query "$1" >"$dir/reply" 2>/dev/null &
  pid=$!
  trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; rm -f "$dir/reply"; rmdir "$dir"' EXIT
  SECONDS=0
  remaining=3
  while ((remaining > 0)) && IFS= read -r -t "$remaining" line; do
    remaining=$((3 - SECONDS))
    answer=$(mdns_answer "$line" "$1") || continue
    answer=${answer%.}
    if [[ "$answer" == ?*.[lL][oO][cC][aA][lL] && "$answer" != *[[:space:]]* ]]; then
      printf '%s\n' "$answer"
      return 0
    fi
  done <"$dir/reply"
  printf '%s\n' -
)

mdns_subnet() {
  local info subnet
  info=$(network_inspect) || return 1
  subnet=${info##*$'\t'}
  if ! awk -F '[./]' '
    !/^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+\/[0-9]+$/ || $5 == 0 { exit 1 }
    { for (i = 1; i <= 5; i++)
        if ($i !~ /^[0-9]+$/ || $i > (i == 5 ? 32 : 255)) exit 1 }
  ' <<<"$subnet"; then
    echo 'Cannot determine local IPv4 subnet' >&2
    return 1
  fi
  printf '%s\n' "$subnet"
}

mdns_print() {
  local ip fingerprint host answer
  [ -n "$1" ] || return 0
  table_reset
  table_set_headers HOST MDNS
  while IFS=$'\t' read -r ip fingerprint _; do
    [ -n "$ip" ] || continue
    host=""
    if [ -r "$STRAND_HOSTS_FILE" ]; then
      host=$(host_alias_for_fingerprint "$fingerprint" || true)
    fi
    answer=$(mdns_lookup "$ip")
    table_add_row "${host:-$ip}" "$answer"
  done <<<"$1"
  table_print
}
