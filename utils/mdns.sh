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
