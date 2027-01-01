#!/bin/sh
# =====================================================================
# qBittorrent-nox (static ARM64) + VueTorrent UI installer for GL-MT6000
# OpenWrt 25.12.7 — stores binary, UI & config on /mnt/seagate to keep /overlay free
# Deploy to router: /etc/qbittorrent_setup.sh
# Usage: sh /etc/qbittorrent_setup.sh
# =====================================================================
set -u

MP="/mnt/seagate"
BASE_DIR="$MP/.qbittorrent"
CFG_DIR="$BASE_DIR/config"
CONF_FILE="$CFG_DIR/qBittorrent/config/qBittorrent.conf"
BIN_PATH="$BASE_DIR/qbittorrent-nox"
BIN_LINK="/usr/bin/qbittorrent-nox"
INIT_PATH="/etc/init.d/qbittorrent"
WEB_PORT="8088"
PEER_PORT="51413"

if ! grep -q " $MP " /proc/mounts 2>/dev/null; then
	echo "ОШИБКА: $MP не смонтирован! Сначала подключите USB-диск, чтобы не забить /overlay." >&2
	exit 1
fi

mkdir -p "$CFG_DIR/qBittorrent/config" "$MP/downloads/.incomplete"

echo "==> Запрашиваем последний релиз userdocs/qbittorrent-nox-static (aarch64)..."
QBIT_URL="$(curl -fsSL --connect-timeout 8 --max-time 20 \
	'https://api.github.com/repos/userdocs/qbittorrent-nox-static/releases/latest' 2>/dev/null \
	| jsonfilter -e '@.assets[*].browser_download_url' 2>/dev/null \
	| grep -iE 'aarch64-qbittorrent-nox$' | head -n 1)"
[ -n "$QBIT_URL" ] || QBIT_URL="https://github.com/userdocs/qbittorrent-nox-static/releases/download/release-5.3.2_v2.1.3/aarch64-qbittorrent-nox"

echo "==> Скачиваем qBittorrent-nox: $QBIT_URL"
TMP_BIN="/tmp/qbittorrent-nox.new.$$"
if ! curl -fL --connect-timeout 10 --max-time 180 -o "$TMP_BIN" "$QBIT_URL" || [ ! -s "$TMP_BIN" ]; then
	rm -f "$TMP_BIN"
	echo "ОШИБКА: не удалось скачать aarch64-qbittorrent-nox." >&2
	exit 1
fi
chmod 0755 "$TMP_BIN"
[ -x "$INIT_PATH" ] && "$INIT_PATH" stop >/dev/null 2>&1 || true
mv -f "$TMP_BIN" "$BIN_PATH"
ln -sf "$BIN_PATH" "$BIN_LINK"

echo "==> Запрашиваем последний релиз VueTorrent UI..."
VT_URL="$(curl -fsSL --connect-timeout 8 --max-time 20 \
	'https://api.github.com/repos/VueTorrent/VueTorrent/releases/latest' 2>/dev/null \
	| jsonfilter -e '@.assets[*].browser_download_url' 2>/dev/null \
	| grep -iE 'vuetorrent\.zip$' | head -n 1)"
[ -n "$VT_URL" ] || VT_URL="https://github.com/VueTorrent/VueTorrent/releases/download/v2.41.0/vuetorrent.zip"

echo "==> Скачиваем VueTorrent: $VT_URL"
TMP_VT="/tmp/vuetorrent.zip.$$"
if curl -fL --connect-timeout 10 --max-time 120 -o "$TMP_VT" "$VT_URL" && [ -s "$TMP_VT" ]; then
	rm -rf "$BASE_DIR/vuetorrent"
	if command -v unzip >/dev/null 2>&1; then
		unzip -oq "$TMP_VT" -d "$BASE_DIR"
	else
		echo "ПРЕДУПРЕЖДЕНИЕ: unzip не найден, будет использован встроенный Web UI."
	fi
	rm -f "$TMP_VT"
else
	rm -f "$TMP_VT"
	echo "ПРЕДУПРЕЖДЕНИЕ: не удалось скачать VueTorrent, будет использован встроенный Web UI."
fi

if [ ! -f "$CONF_FILE" ]; then
	echo "==> Создаём конфигурацию $CONF_FILE..."
	ALT_UI="false"
	[ -d "$BASE_DIR/vuetorrent/public" ] && ALT_UI="true"
	cat > "$CONF_FILE" << EOF
[LegalNotice]
Accepted=true

[BitTorrent]
Session\\DefaultSavePath=/mnt/seagate/downloads
Session\\TempPathEnabled=true
Session\\TempPath=/mnt/seagate/downloads/.incomplete
Session\\Port=$PEER_PORT
Session\\QueueingSystemEnabled=true
Session\\MaxActiveDownloads=3
Session\\MaxActiveTorrents=8
Session\\GlobalMaxConnections=200
Session\\MaxConnectionsPerTorrent=50
Session\\Preallocation=false
Session\\DHTEnabled=true
Session\\PeXEnabled=true
Session\\LSDEnabled=true

[Preferences]
Connection\\UPnP=true
WebUI\\Port=$WEB_PORT
WebUI\\Address=*
WebUI\\LocalHostAuth=false
WebUI\\AuthSubnetWhitelistEnabled=true
WebUI\\AuthSubnetWhitelist=192.168.1.0/24, 100.64.0.0/10, 127.0.0.1/32
WebUI\\CSRFProtection=false
WebUI\\AlternativeUIEnabled=$ALT_UI
WebUI\\RootFolder=$BASE_DIR/vuetorrent
EOF
else
	echo "==> Существующий $CONF_FILE сохранён."
fi

cat > "$INIT_PATH" << EOF
#!/bin/sh /etc/rc.common

START=97
STOP=15
USE_PROCD=1

start_service() {
	grep -q ' /mnt/seagate ' /proc/mounts 2>/dev/null || return 1
	[ -x "$BIN_PATH" ] || return 1
	mkdir -p "$CFG_DIR/qBittorrent/config" "$MP/downloads/.incomplete"
	procd_open_instance
	procd_set_param command "$BIN_PATH" --profile="$CFG_DIR" --webui-port=$WEB_PORT
	procd_set_param respawn 3600 5 5
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_close_instance
}
EOF
chmod 0755 "$INIT_PATH"

"$INIT_PATH" enable >/dev/null 2>&1 || true
"$INIT_PATH" restart

echo "==> qBittorrent-nox + VueTorrent установлен и запущен!"
echo "    Web UI: http://192.168.1.1:$WEB_PORT/"
echo "    Бинарник и конфиг: $BASE_DIR"
