#!/bin/sh
# =====================================================================
# TorrServer (YouROK/TorrServer) installer & configurator for GL-MT6000
# OpenWrt 25.12.7 (aarch64_cortex-a53) + optional Seagate USB 3.0 storage
# Deploy to router: /etc/torrserver_setup.sh
# Usage: sh /etc/torrserver_setup.sh [optional_binary_url]
# =====================================================================
set -u

CUSTOM_URL="${1:-}"
BIN_PATH="/usr/bin/torrserver"
INIT_PATH="/etc/init.d/torrserver"
PORT="8090"

if mountpoint -q /mnt/seagate 2>/dev/null || grep -q ' /mnt/seagate ' /proc/mounts 2>/dev/null; then
	DATA_DIR="/mnt/seagate/.torrserver"
else
	DATA_DIR="/tmp/torrserver"
fi

echo "==> Целевая директория данных TorrServer: $DATA_DIR"
mkdir -p "$DATA_DIR/cache"

if [ -n "$CUSTOM_URL" ]; then
	DL_URL="$CUSTOM_URL"
else
	echo "==> Запрашиваем последний релиз YouROK/TorrServer..."
	DL_URL="$(curl -fsSL --connect-timeout 8 --max-time 20 \
		'https://api.github.com/repos/YouROK/TorrServer/releases/latest' 2>/dev/null \
		| jsonfilter -e '@.assets[*].browser_download_url' 2>/dev/null \
		| grep -E 'TorrServer-linux-arm64$' | head -n 1)"
	if [ -z "$DL_URL" ]; then
		DL_URL="https://github.com/YouROK/TorrServer/releases/latest/download/TorrServer-linux-arm64"
	fi
fi

echo "==> Скачиваем: $DL_URL"
TMP_BIN="/tmp/torrserver.new.$$"
if ! curl -fL --connect-timeout 10 --max-time 180 -o "$TMP_BIN" "$DL_URL"; then
	rm -f "$TMP_BIN"
	echo "ОШИБКА: не удалось скачать бинарник TorrServer." >&2
	exit 1
fi

if [ ! -s "$TMP_BIN" ]; then
	rm -f "$TMP_BIN"
	echo "ОШИБКА: скачанный файл пуст." >&2
	exit 1
fi

chmod 0755 "$TMP_BIN"
if [ -x "$INIT_PATH" ]; then
	"$INIT_PATH" stop >/dev/null 2>&1 || true
fi
mv -f "$TMP_BIN" "$BIN_PATH"

SETTINGS_FILE="$DATA_DIR/settings.json"
if [ ! -f "$SETTINGS_FILE" ]; then
	echo "==> Создаём оптимальный $SETTINGS_FILE для GL-MT6000..."
	cat > "$SETTINGS_FILE" << EOF
{
  "BitTorr": {
    "CacheSize": 268435456,
    "ReaderReadAHead": 95,
    "PreloadCache": 50,
    "UseDisk": true,
    "TorrentsSavePath": "$DATA_DIR/cache",
    "RemoveCacheOnDrop": true,
    "ForceEncrypt": false,
    "RetrackersMode": 1,
    "ConnectionsLimit": 25,
    "EnableIPv6": false,
    "EnableDebug": false,
    "DisableTCP": false,
    "DisableUTP": false,
    "DisableUPNP": false,
    "DisableDHT": false,
    "DisablePEX": false,
    "DisableUpload": false,
    "DownloadRateLimit": 0,
    "UploadRateLimit": 0,
    "PeersListenPort": 0,
    "ResponsiveMode": true
  }
}
EOF
else
	echo "==> Существующий $SETTINGS_FILE сохранён без изменений."
fi

cat > "$INIT_PATH" << EOF
#!/bin/sh /etc/rc.common

START=96
STOP=15
USE_PROCD=1

start_service() {
	local data_dir="/tmp/torrserver"
	if mountpoint -q /mnt/seagate 2>/dev/null || grep -q ' /mnt/seagate ' /proc/mounts 2>/dev/null; then
		data_dir="/mnt/seagate/.torrserver"
	fi
	mkdir -p "\$data_dir/cache"
	procd_open_instance
	procd_set_param command /usr/bin/torrserver -p $PORT -d "\$data_dir"
	procd_set_param respawn 3600 5 5
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_close_instance
}
EOF
chmod 0755 "$INIT_PATH"

"$INIT_PATH" enable >/dev/null 2>&1 || true
"$INIT_PATH" restart

echo "==> TorrServer установлен и запущен на порту $PORT."
echo "    Web UI: http://$(uci -q get network.lan.ipaddr || echo 192.168.1.1):$PORT/"
echo "    Данные: $DATA_DIR"
