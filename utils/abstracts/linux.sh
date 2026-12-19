network_scan() {
  nmap -sT -Pn -n -p 22 --open "$@" 2>/dev/null
}

network_inspect() {
  local cidr
  local gateway
  local iface
  local me
  local subnet_cidr
  gateway="$(ip route show default | awk 'NR==1 {print $3}')"
  iface="$(ip route show default | awk 'NR==1 {print $5}')"
  cidr="$(
    ip -o -f inet addr show dev "$iface" scope global \
      | awk 'NR==1 {print $4}'
  )"
  me="$(awk -F/ 'NR==1 {print $1}' <<<"$cidr")"
  subnet_cidr="$(
    ip route show dev "$iface" proto kernel scope link \
      | awk 'NR==1 {print $1}'
  )"
  printf '%s\t%s\t%s\t%s\n' "$gateway" "$iface" "$me" "${subnet_cidr:-$cidr}"
}

MDNS_TOOL=avahi-browse

mdns_browse() {
  "$MDNS_TOOL" -rtp _ssh._tcp | awk -F ';' '
    $1 == "=" && $3 == "IPv4" && $6 == "local" { print $8, $7 }
    $1 == "=" && $3 == "IPv6" && $6 == "local" { print "-", $7 }
  '
}
