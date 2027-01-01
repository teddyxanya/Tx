#!/bin/sh
set -e
URL="https://raw.githubusercontent.com/teddyxanya/Gemini-Proxy-Checker/main/smartdns_direct.list"
OUT="/etc/dnsmasq.d/smartdns_eof.conf"
TMP="/tmp/smartdns_direct.list.tmp"
TMP_OUT="/tmp/smartdns_eof.conf.tmp"

mkdir -p /etc/dnsmasq.d
wget -qO "$TMP" "$URL" || curl -fsSL -o "$TMP" "$URL"
[ -s "$TMP" ] || { echo "Empty smartdns_direct.list"; rm -f "$TMP"; exit 1; }

awk '
{
  sub(/\r$/, "")
  sub(/^[[:space:]]+/, "")
  sub(/[[:space:]]+$/, "")
  if ($0 == "" || substr($0, 1, 1) == "#") next
  sub(/^\./, "")
  d = tolower($0)
  if (d == "github.com" || d ~ /\.github\.com$/) next
  if (d == "githubusercontent.com" || d ~ /\.githubusercontent\.com$/) next
  if (d == "githubassets.com" || d ~ /\.githubassets\.com$/) next
  if (d ~ /steam/ || d == "valvesoftware.com" || d ~ /\.valvesoftware\.com$/) next
  if (!(d in seen)) {
    seen[d] = 1
    print "server=/" d "/127.0.0.1#5054"
  }
}
END {
  extras[1] = "clients6.google.com"
  extras[2] = "jnn-pa.googleapis.com"
  extras[3] = "firebaseinstallations.googleapis.com"
  for (i = 1; i <= 3; i++) {
    ed = extras[i]
    if (!(ed in seen)) {
      seen[ed] = 1
      print "server=/" ed "/127.0.0.1#5054"
    }
  }
}
' "$TMP" > "$TMP_OUT"

CNT="$(wc -l < "$TMP_OUT")"
[ "$CNT" -gt 100 ] || { echo "Unexpectedly small list ($CNT)"; rm -f "$TMP" "$TMP_OUT"; exit 1; }

mv "$TMP_OUT" "$OUT"
rm -f "$TMP"
/etc/init.d/dnsmasq reload 2>/dev/null || /etc/init.d/dnsmasq restart
echo "Updated $OUT with $CNT Smart DNS domains"
