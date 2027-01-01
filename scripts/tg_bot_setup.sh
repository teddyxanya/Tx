#!/bin/sh
# =====================================================================
# Setup script for lightweight OpenWrt Telegram Bot (/etc/tg_bot.sh)
# Deploy to router: /etc/tg_bot_setup.sh
# Usage: sh /etc/tg_bot_setup.sh
# =====================================================================
set -u

CONF="/etc/tg_bot.conf"
INIT="/etc/init.d/tg_bot"

echo "==> Проверяем зависимости (curl, jsonfilter, etherwake)..."
MISS=""
command -v curl >/dev/null 2>&1 || MISS="$MISS curl"
command -v jsonfilter >/dev/null 2>&1 || MISS="$MISS jsonfilter"
if [ -n "$MISS" ]; then
	if command -v apk >/dev/null 2>&1; then
		apk update && apk add $MISS
	elif command -v opkg >/dev/null 2>&1; then
		opkg update && opkg install $MISS
	else
		echo "ОШИБКА: установите пакеты вручную:$MISS" >&2
		exit 1
	fi
fi

if ! command -v etherwake >/dev/null 2>&1; then
	echo "Подсказка: для /wol установите пакет: apk add etherwake"
fi

if [ ! -f "$CONF" ]; then
	cat > "$CONF" << 'EOF'
# Заполните BOT_TOKEN и CHAT_ID (можно также через Tx -> Настройка OpenWrt)
BOT_TOKEN=''
CHAT_ID=''
MIHOMO_API='http://127.0.0.1:9090'
MIHOMO_SECRET=''
PROXY_GROUP='🚀 PROXY'
WOL_MAC=''
WOL_IFACE='br-lan'
TR_URL='http://127.0.0.1:9091/transmission/rpc'
TR_USER=''
TR_PASS=''
EOF
	chmod 600 "$CONF"
	echo "==> Создан шаблон $CONF"
fi

cat > "$INIT" << 'EOF'
#!/bin/sh /etc/rc.common

START=98
STOP=10
USE_PROCD=1

start_service() {
	[ -x /etc/tg_bot.sh ] || [ -f /etc/tg_bot.sh ] || return 1
	[ -f /etc/tg_bot.conf ] || return 1
	procd_open_instance
	procd_set_param command /bin/sh /etc/tg_bot.sh
	procd_set_param respawn 3600 5 5
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_close_instance
}
EOF
chmod 0755 "$INIT"

[ -f /etc/tg_bot.sh ] && chmod 0755 /etc/tg_bot.sh

. "$CONF"
if [ -n "${BOT_TOKEN:-}" ] && [ -n "${CHAT_ID:-}" ]; then
	"$INIT" enable >/dev/null 2>&1 || true
	"$INIT" restart
	echo "==> Telegram-бот запущен."
else
	echo "==> Сервис $INIT создан. Заполните BOT_TOKEN и CHAT_ID в $CONF (или через Tx) и запустите /etc/init.d/tg_bot start."
fi
