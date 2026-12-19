network_scan() {
  local hard_limit
  local limit
  hard_limit=$(ulimit -Hn) || return
  limit=1024
  if [[ "$hard_limit" != unlimited ]] && ((hard_limit < limit)); then
    limit=$hard_limit
  fi
  ulimit -Sn "$limit" || return
  ulimit -Hn "$limit" || return
  nmap -sT -Pn -n -p 22 --open "$@" 2>/dev/null
}

network_inspect() {
  local gateway
  local iface
  local me
  local netmask_hex
  local prefix
  local subnet_cidr
  gateway="$(route -n get default | awk '/gateway:/ {print $2}')"
  iface="$(route -n get default | awk '/interface:/ {print $2}')"
  me="$(
    ifconfig "$iface" \
      | awk '/inet / && $2 != "127.0.0.1" {print $2; exit}'
  )"
  netmask_hex="$(
    ifconfig "$iface" \
      | awk '/inet / && $2 != "127.0.0.1" {print $4; exit}'
  )"
  prefix="$(inspect_netmask_prefix "$netmask_hex")"
  subnet_cidr="$(inspect_subnet_cidr "$me" "$netmask_hex" "$prefix")"
  printf '%s\t%s\t%s\t%s\n' "$gateway" "$iface" "$me" "$subnet_cidr"
}

inspect_netmask_prefix() {
  local netmask_hex
  local value
  local bit
  local prefix
  netmask_hex="${1#0x}"
  value=$((16#$netmask_hex))
  prefix=0
  for ((bit = 31; bit >= 0; bit--)); do
    if (((value >> bit) & 1)); then
      prefix=$((prefix + 1))
    fi
  done
  echo "$prefix"
}

inspect_subnet_cidr() {
  local a b c d value prefix ip subnet
  IFS=. read -r a b c d <<<"$1"
  value=$((16#${2#0x}))
  prefix="$3"
  ip=$((((a << 24) | (b << 16) | (c << 8) | d)))
  subnet=$((ip & value))
  printf '%d.%d.%d.%d/%s\n' \
    "$(((subnet >> 24) & 255))" \
    "$(((subnet >> 16) & 255))" \
    "$(((subnet >> 8) & 255))" \
    "$((subnet & 255))" \
    "$prefix"
}

MDNS_TOOL=dns-sd

mdns_stop() {
  local pid
  for pid in "$@"; do
    kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
}

# dns-sd keeps listening until stopped. Bound the number of subscriptions.
mdns_listen() (
  local query duration
  local -a listeners
  listeners=()
  duration=3
  if [ "$1" = A ]; then
    duration=1
  fi
  trap 'mdns_stop "${listeners[@]}"' EXIT
  while IFS= read -r query; do
    [ -n "$query" ] || continue
    if ((${#listeners[@]} >= 32)); then
      sleep "$duration"
      mdns_stop "${listeners[@]}"
      listeners=()
    fi
    case "$1" in
      TYPES) "$MDNS_TOOL" -B "$query" local. & ;;
      SRV) "$MDNS_TOOL" -Z "$query" local. & ;;
      A) "$MDNS_TOOL" -Q "$query" A & ;;
    esac
    listeners+=("$!")
  done <<<"$2"
  sleep "$duration"
)

mdns_browse() {
  local types hosts
  types=$(mdns_listen TYPES _services._dns-sd._udp | awk '
    $2 == "Add" && NF >= 7 {
      protocol = tolower($(NF-1))
      sub(/[.](local[.]?)?$/, "", protocol)
      service = tolower($NF)
      if (protocol !~ /^_(tcp|udp)$/ || service !~ /^_[a-z0-9_-]+$/) next
      type = service "." protocol
      if (!seen[type]++) print type
    }
  ') || return 1
  [ -n "$types" ] || return 0
  hosts=$(mdns_listen SRV "$types" | awk '
    /^;/ { next }
    {
      for (i = 2; i + 4 <= NF; i++) {
        if ($i != "SRV" || $(i+1) !~ /^[0-9]+$/ || $(i+2) !~ /^[0-9]+$/ ||
            $(i+3) !~ /^[0-9]+$/) continue
        target = $(i+4)
        if (tolower(target) !~ /^[[:alnum:]_][[:alnum:]_.-]*[.]local[.]?$/) continue
        sub(/[.]$/, "", target)
        if (!seen[tolower(target)]++) print target "."
        break
      }
    }
  ') || return 1
  [ -n "$hosts" ] || return 0
  # Keep each advertised name even when no address record arrives.
  printf '%s\n' "$hosts" | awk '{ print "-", $0 }'
  mdns_listen A "$hosts" | awk '
    $2 == "Add" && NF >= 7 && $(NF-2) ~ /^(Addr|A)$/ { print $NF, $(NF-3) }
  '
}
