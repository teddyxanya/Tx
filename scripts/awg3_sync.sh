#!/bin/sh
set -e
# Sync WireGuard / AmneziaWG 3.1 nodes from e0f subscription into OpenWrt UCI network.awg0
# Usage:
#   /etc/awg3_sync.sh --refresh          Fetch fresh AWG 3.1 nodes into /etc/awg3_nodes.yaml
#   /etc/awg3_sync.sh --list             Print active node and all AWG 3.1 node names
#   /etc/awg3_sync.sh [node_name]        Switch awg0 to matching AWG 3.1 node (default: "Germany AWG3 (Relay)")

NODES_FILE="/etc/awg3_nodes.yaml"
MIHOMO_CFG="/etc/mihomo/config.yaml"

do_refresh() {
  [ -s "$MIHOMO_CFG" ] || { echo "ERROR: $MIHOMO_CFG not found" >&2; exit 1; }
  SUB_URL="$(awk '/sub-e0f:/,/path:/' "$MIHOMO_CFG" | awk '/url:/{sub(/.*url:[[:space:]]*/, ""); gsub(/["'\''\r]/, ""); sub(/[[:space:]]+$/, ""); print; exit}')"
  [ -n "$SUB_URL" ] || { echo "ERROR: sub-e0f url not found in $MIHOMO_CFG" >&2; exit 1; }

  case "$SUB_URL" in
    *awg=0*) FETCH_URL="$(printf '%s' "$SUB_URL" | sed 's/awg=0/awg=1/g')" ;;
    *awg=1*) FETCH_URL="$SUB_URL" ;;
    *\?*)    FETCH_URL="${SUB_URL}&awg=1" ;;
    *)       FETCH_URL="${SUB_URL}?awg=1" ;;
  esac

  TMP="/tmp/awg3_nodes.yaml.tmp"
  rm -f "$TMP"
  curl -fsSL --max-time 20 -A "mihomo/1.19.36" -o "$TMP" "$FETCH_URL" || wget -qO "$TMP" "$FETCH_URL"
  [ -s "$TMP" ] || { echo "ERROR: empty subscription response" >&2; rm -f "$TMP"; exit 1; }
  CNT="$(grep -c 'type: "wireguard"' "$TMP" 2>/dev/null || grep -c 'type: wireguard' "$TMP" 2>/dev/null || true)"
  [ "${CNT:-0}" -gt 0 ] || { echo "ERROR: no wireguard/AWG nodes in subscription" >&2; rm -f "$TMP"; exit 1; }
  mv "$TMP" "$NODES_FILE"
  chmod 600 "$NODES_FILE"
  echo "OK: refreshed $CNT AWG 3.1 nodes into $NODES_FILE"
}

do_list() {
  [ -s "$NODES_FILE" ] || do_refresh >/dev/null
  ACTIVE="$(uci -q get network.awg0.description || uci -q get network.@amneziawg_awg0[0].description || true)"
  awk '
  function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
  function unq(s) {
    s = trim(s)
    if (substr(s,1,1) == "\"" && substr(s,length(s),1) == "\"") s = substr(s,2,length(s)-2)
    else if (substr(s,1,1) == "\x27" && substr(s,length(s),1) == "\x27") s = substr(s,2,length(s)-2)
    return s
  }
  /^[[:space:]]*-[[:space:]]*name:/ {
    if (in_n && is_wg && cur != "") print cur
    in_n = 1; is_wg = 0
    sub(/^[[:space:]]*-[[:space:]]*name:[[:space:]]*/, "")
    cur = unq($0)
    next
  }
  in_n && /^[[:space:]]+type:[[:space:]]*"?wireguard"?/ { is_wg = 1 }
  END { if (in_n && is_wg && cur != "") print cur }
  ' "$NODES_FILE"
}

case "${1:-}" in
  --refresh)
    do_refresh
    exit 0
    ;;
  --list)
    do_list
    exit 0
    ;;
esac

[ -s "$NODES_FILE" ] || do_refresh >/dev/null
QUERY="${1:-Germany AWG3 (Relay)}"

PARSED="$(awk -v q="$QUERY" '
function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
function unq(s) {
  s = trim(s)
  if (substr(s,1,1) == "\"" && substr(s,length(s),1) == "\"") s = substr(s,2,length(s)-2)
  else if (substr(s,1,1) == "\x27" && substr(s,length(s),1) == "\x27") s = substr(s,2,length(s)-2)
  return s
}
function flush_node() {
  if (in_node && kv["type"] == "wireguard") {
    exact = (kv["name"] == q)
    substr_ok = (index(kv["name"], q) > 0)
    if (exact || substr_ok) {
      is_relay = (index(kv["name"], "Relay") > 0)
      want_relay = (index(q, "Relay") > 0)
      if (!found || exact || (!best_exact && !want_relay && best_is_relay && !is_relay)) {
        delete best
        for (k in kv) best[k] = kv[k]
        found = 1
        best_exact = exact
        best_is_relay = is_relay
      }
    }
  }
}
/^[[:space:]]*-[[:space:]]*name:/ {
  flush_node()
  delete kv
  in_node = 1
  sub(/^[[:space:]]*-[[:space:]]*name:[[:space:]]*/, "")
  kv["name"] = unq($0)
  next
}
in_node && /^[[:space:]]+[a-zA-Z0-9_-]+:/ {
  line = $0
  sub(/^[[:space:]]+/, "", line)
  idx = index(line, ":")
  k = substr(line, 1, idx - 1)
  v = unq(substr(line, idx + 1))
  if (v != "") kv[k] = v
}
END {
  flush_node()
  if (!found) exit 2
  keys = "name server port ip private-key public-key pre-shared-key preshared-key mtu jc jmin jmax s1 s2 s3 s4 h1 h2 h3 h4 i1 i2 i3 i4 i5 header_protection_key content_padding_addition random_trailers disable_cookies rekey_after_time rekey_timeout reject_after_time keepalive_timeout max_handshake_attempts"
  n = split(keys, ka, " ")
  for (i = 1; i <= n; i++) {
    k = ka[i]
    if (k in best) {
      val = best[k]
      gsub(/\x27/, "\x27\\\x27\x27", val)
      vk = k
      gsub(/-/, "_", vk)
      printf "N_%s=\x27%s\x27\n", vk, val
    }
  }
}
' "$NODES_FILE")" || { echo "ERROR: No AWG node matching '$QUERY' in $NODES_FILE" >&2; exit 1; }

eval "$PARSED"

[ -n "$N_private_key" ] && [ -n "$N_public_key" ] && [ -n "$N_server" ] && [ -n "$N_port" ] && [ -n "$N_ip" ] || {
  echo "ERROR: Incomplete AWG node fields for '$N_name'" >&2
  exit 1
}

PSK="${N_pre_shared_key:-$N_preshared_key}"
MTU="${N_mtu:-1280}"
IP_CLEAN="${N_ip%%/*}"
ADDR_CIDR="${IP_CLEAN}/32"

uci -q delete network.awg0 || true
while uci -q delete network.@amneziawg_awg0[0]; do :; done
uci -q delete network.awg0_rt || true
uci -q delete network.awg0_rule || true

uci set network.awg0='interface'
uci set network.awg0.proto='amneziawg'
uci set network.awg0.description="$N_name"
uci set network.awg0.private_key="$N_private_key"
uci add_list network.awg0.addresses="$ADDR_CIDR"
uci set network.awg0.mtu="$MTU"
uci set network.awg0.fwmark='0x40000000'

[ -n "$N_jc" ]   && uci set network.awg0.awg_jc="$N_jc"
[ -n "$N_jmin" ] && uci set network.awg0.awg_jmin="$N_jmin"
[ -n "$N_jmax" ] && uci set network.awg0.awg_jmax="$N_jmax"
[ -n "$N_s1" ]   && uci set network.awg0.awg_s1="$N_s1"
[ -n "$N_s2" ]   && uci set network.awg0.awg_s2="$N_s2"
[ -n "$N_s3" ]   && uci set network.awg0.awg_s3="$N_s3"
[ -n "$N_s4" ]   && uci set network.awg0.awg_s4="$N_s4"
[ -n "$N_h1" ]   && uci set network.awg0.awg_h1="$N_h1"
[ -n "$N_h2" ]   && uci set network.awg0.awg_h2="$N_h2"
[ -n "$N_h3" ]   && uci set network.awg0.awg_h3="$N_h3"
[ -n "$N_h4" ]   && uci set network.awg0.awg_h4="$N_h4"
[ -n "$N_i1" ]   && uci set network.awg0.awg_i1="$N_i1"
[ -n "$N_i2" ]   && uci set network.awg0.awg_i2="$N_i2"
[ -n "$N_i3" ]   && uci set network.awg0.awg_i3="$N_i3"
[ -n "$N_i4" ]   && uci set network.awg0.awg_i4="$N_i4"
[ -n "$N_i5" ]   && uci set network.awg0.awg_i5="$N_i5"
[ -n "$N_header_protection_key" ]    && uci set network.awg0.awg_header_protection_key="$N_header_protection_key"
[ -n "$N_content_padding_addition" ] && uci set network.awg0.awg_content_padding_addition="$N_content_padding_addition"
[ "$N_random_trailers" = "true" ] || [ "$N_random_trailers" = "1" ] || [ "$N_random_trailers" = "on" ] && uci set network.awg0.awg_random_trailers='1'
[ "$N_disable_cookies" = "true" ] || [ "$N_disable_cookies" = "1" ] || [ "$N_disable_cookies" = "on" ] && uci set network.awg0.awg_disable_cookies='1'

uci add network amneziawg_awg0 >/dev/null
uci set network.@amneziawg_awg0[0].description="$N_name"
uci set network.@amneziawg_awg0[0].public_key="$N_public_key"
[ -n "$PSK" ] && uci set network.@amneziawg_awg0[0].preshared_key="$PSK"
uci set network.@amneziawg_awg0[0].endpoint_host="$N_server"
uci set network.@amneziawg_awg0[0].endpoint_port="$N_port"
uci add_list network.@amneziawg_awg0[0].allowed_ips='0.0.0.0/0'
uci set network.@amneziawg_awg0[0].route_allowed_ips='0'
uci set network.@amneziawg_awg0[0].persistent_keepalive='25'

uci set network.awg0_rt='route'
uci set network.awg0_rt.interface='awg0'
uci set network.awg0_rt.target='0.0.0.0/0'
uci set network.awg0_rt.table='110'

uci set network.awg0_rule='rule'
uci set network.awg0_rule.src="$ADDR_CIDR"
uci set network.awg0_rule.lookup='110'
uci set network.awg0_rule.priority='110'

uci commit network

if ! uci -q get firewall.awg0 >/dev/null 2>&1; then
  uci set firewall.awg0='zone'
  uci set firewall.awg0.name='awg0'
  uci add_list firewall.awg0.network='awg0'
  uci set firewall.awg0.input='REJECT'
  uci set firewall.awg0.output='ACCEPT'
  uci set firewall.awg0.forward='REJECT'
  uci set firewall.awg0.masq='1'
  uci set firewall.awg0.mtu_fix='1'
  uci set firewall.lan_to_awg0='forwarding'
  uci set firewall.lan_to_awg0.src='lan'
  uci set firewall.lan_to_awg0.dest='awg0'
  uci commit firewall
  /etc/init.d/firewall reload >/dev/null 2>&1 || true
fi

ifdown awg0 >/dev/null 2>&1 || true
/etc/init.d/network reload >/dev/null 2>&1 || true
sleep 1
ifup awg0
sleep 2
HS="$(awg show awg0 latest-handshakes 2>/dev/null | awk '{print $2}' | head -n1)"
echo "Synced kernel awg0 -> $N_name (port $N_port, mtu $MTU, handshake=${HS:-0})"
