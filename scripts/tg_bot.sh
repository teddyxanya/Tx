#!/bin/sh
# =====================================================================
# Lightweight Telegram Bot for OpenWrt (GL-MT6000) — BusyBox ash + curl
# Zero Python/Node dependencies. Uses curl + jsonfilter.
# Deploy to router: /etc/tg_bot.sh
# Config: /etc/tg_bot.conf
# Test:   sh /etc/tg_bot.sh --test
# =====================================================================

CONF="/etc/tg_bot.conf"
[ -f "$CONF" ] && . "$CONF"

BOT_TOKEN="${BOT_TOKEN:-}"
CHAT_ID="${CHAT_ID:-}"
MIHOMO_API="${MIHOMO_API:-http://127.0.0.1:9090}"
MIHOMO_SECRET="${MIHOMO_SECRET:-}"
PROXY_GROUP="${PROXY_GROUP:-🚀 PROXY}"
WOL_MAC="${WOL_MAC:-}"
WOL_IFACE="${WOL_IFACE:-br-lan}"
TR_URL="${TR_URL:-http://127.0.0.1:9091/transmission/rpc}"
TR_USER="${TR_USER:-}"
TR_PASS="${TR_PASS:-}"
QBIT_URL="${QBIT_URL:-http://127.0.0.1:8088}"
TG_PROXY="${TG_PROXY:-http://127.0.0.1:7890}"

API="https://api.telegram.org/bot${BOT_TOKEN}"
OFFSET_FILE="/tmp/tg_bot.offset"
NODES_FILE="/tmp/tg_bot.nodes"

tg_curl() {
	if [ -n "$TG_PROXY" ]; then
		case "$TG_PROXY" in
			*127.0.0.1:7890*|*localhost:7890*)
				if pidof mihomo >/dev/null 2>&1; then
					curl -fsSL -x "$TG_PROXY" "$@"
					return $?
				fi
				;;
			*)
				curl -fsSL -x "$TG_PROXY" "$@"
				return $?
				;;
		esac
	fi
	curl -fsSL "$@"
}

if [ -z "$BOT_TOKEN" ] || [ -z "$CHAT_ID" ]; then
	echo "ОШИБКА: BOT_TOKEN или CHAT_ID не заданы в $CONF" >&2
	exit 1
fi

urlenc() {
	printf '%s' "$1" | awk '
	BEGIN {
		for (i = 0; i < 256; i++) ord[sprintf("%c", i)] = i
	}
	{
		s = $0
		for (i = 1; i <= length(s); i++) {
			c = substr(s, i, 1)
			if (c ~ /[A-Za-z0-9._~-]/) printf "%s", c
			else printf "%%%02X", ord[c]
		}
	}'
}

json_esc() {
	printf '%s' "$1" | awk '
	{
		gsub(/\\/, "\\\\")
		gsub(/"/, "\\\"")
		gsub(/\r/, "")
		if (NR > 1) printf "\\n"
		printf "%s", $0
	}'
}

tg_send() {
	local text="$1" markup="${2:-}" payload
	if [ -n "$markup" ]; then
		payload="$(printf '{"chat_id":"%s","text":"%s","reply_markup":%s}' "$CHAT_ID" "$(json_esc "$text")" "$markup")"
	else
		payload="$(printf '{"chat_id":"%s","text":"%s"}' "$CHAT_ID" "$(json_esc "$text")")"
	fi
	tg_curl --connect-timeout 8 --max-time 15 -X POST \
		-H 'Content-Type: application/json' \
		-d "$payload" \
		"${API}/sendMessage" >/dev/null 2>&1
}

tg_answer_cb() {
	local cbid="$1" txt="$2"
	tg_curl --connect-timeout 5 --max-time 10 -X POST \
		-H 'Content-Type: application/json' \
		-d "$(printf '{"callback_query_id":"%s","text":"%s"}' "$(json_esc "$cbid")" "$(json_esc "$txt")")" \
		"${API}/answerCallbackQuery" >/dev/null 2>&1 || true
}

mihomo_get() {
	local ep="$1"
	if [ -n "$MIHOMO_SECRET" ]; then
		curl -fsSL --connect-timeout 4 --max-time 8 -H "Authorization: Bearer ${MIHOMO_SECRET}" "${MIHOMO_API}${ep}" 2>/dev/null
	else
		curl -fsSL --connect-timeout 4 --max-time 8 "${MIHOMO_API}${ep}" 2>/dev/null
	fi
}

mihomo_put_proxy() {
	local grp_enc="$1" node="$2" body rc
	body="$(printf '{"name":"%s"}' "$(json_esc "$node")")"
	if [ -n "$MIHOMO_SECRET" ]; then
		curl -fsSL --connect-timeout 4 --max-time 8 -X PUT \
			-H "Authorization: Bearer ${MIHOMO_SECRET}" \
			-H 'Content-Type: application/json' \
			-d "$body" "${MIHOMO_API}/proxies/${grp_enc}" >/dev/null 2>&1
		rc=$?
	else
		curl -fsSL --connect-timeout 4 --max-time 8 -X PUT \
			-H 'Content-Type: application/json' \
			-d "$body" "${MIHOMO_API}/proxies/${grp_enc}" >/dev/null 2>&1
		rc=$?
	fi
	return $rc
}

svc_icon() {
	pidof "$1" >/dev/null 2>&1 && printf 'ON' || printf 'OFF'
}

cmd_status() {
	local up load ram_t ram_a ram_u temp disk="не смонтирован" cur_node="?" grp_enc raw
	up="$(uptime | sed 's/^ *//')"
	load="$(awk '{print $1", "$2", "$3}' /proc/loadavg 2>/dev/null)"
	ram_t="$(awk '/^MemTotal:/ {print int($2/1024)}' /proc/meminfo 2>/dev/null)"
	ram_a="$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo 2>/dev/null)"
	ram_u=$((ram_t - ram_a))
	if [ -r /sys/class/thermal/thermal_zone0/temp ]; then
		temp="$(awk '{printf "%.1fC", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null)"
	else
		temp="n/a"
	fi
	if grep -q ' /mnt/seagate ' /proc/mounts 2>/dev/null; then
		disk="$(df -h /mnt/seagate 2>/dev/null | awk 'NR==2 {print $3"/"$2" ("$5")"}')"
	fi
	grp_enc="$(urlenc "$PROXY_GROUP")"
	raw="$(mihomo_get "/proxies/${grp_enc}")"
	if [ -n "$raw" ]; then
		cur_node="$(printf '%s' "$raw" | jsonfilter -e '@.now' 2>/dev/null || echo '?')"
	fi
	tg_send "GL-MT6000 Статус
Load: ${load}
RAM: ${ram_u}/${ram_t} MB
Temp: ${temp}
Seagate: ${disk}
Mihomo (${PROXY_GROUP}): ${cur_node}

Службы:
- mihomo: $(svc_icon mihomo)
- nfqws2: $(svc_icon nfqws2)
- doh: $(svc_icon https-dns-proxy)
- torrserver: $(svc_icon torrserver)
- qbittorrent: $(svc_icon qbittorrent-nox)
- transmission: $(svc_icon transmission-daemon)
- tailscale: $(svc_icon tailscaled)

${up}"
}

cmd_nas() {
	local disk="не смонтирован"
	if grep -q ' /mnt/seagate ' /proc/mounts 2>/dev/null; then
		disk="$(df -h /mnt/seagate 2>/dev/null | awk 'NR==2 {print $3" / "$2" ("$5"), своб. "$4}')"
	fi
	tg_send "USB / NAS (/mnt/seagate)
Диск: ${disk}
- qBittorrent: $(svc_icon qbittorrent-nox)
- Transmission: $(svc_icon transmission-daemon)
- TorrServer: $(svc_icon torrserver)
- FileBrowser: $(svc_icon filebrowser)
- MiniDLNA: $(svc_icon minidlnad)
- Samba4: $(svc_icon smbd)"
}

cmd_proxy() {
	local arg="$1" grp_enc raw cur idx=0 target="" kb="" row="" line
	grp_enc="$(urlenc "$PROXY_GROUP")"
	raw="$(mihomo_get "/proxies/${grp_enc}")"
	if [ -z "$raw" ]; then
		tg_send "Ошибка: не удалось подключиться к Mihomo API (${MIHOMO_API})."
		return
	fi
	cur="$(printf '%s' "$raw" | jsonfilter -e '@.now' 2>/dev/null || echo '?')"
	printf '%s' "$raw" | jsonfilter -e '@.all[*]' 2>/dev/null > "$NODES_FILE"

	if [ -n "$arg" ]; then
		case "$arg" in
			*[!0-9]*) target="$arg" ;;
			*) target="$(sed -n "${arg}p" "$NODES_FILE")" ;;
		esac
		if [ -z "$target" ]; then
			tg_send "Узел не найден: ${arg}"
			return
		fi
		if mihomo_put_proxy "$grp_enc" "$target"; then
			tg_send "Переключено [${PROXY_GROUP}] -> ${target}"
		else
			tg_send "Не удалось переключить [${PROXY_GROUP}] на ${target}"
		fi
		return
	fi

	kb='{"inline_keyboard":['
	idx=0
	while IFS= read -r line; do
		[ -z "$line" ] && continue
		idx=$((idx + 1))
		[ "$idx" -gt 12 ] && break
		local btn
		btn="$(printf '{"text":"%s%s","callback_data":"px:%s"}' "$([ "$line" = "$cur" ] && printf '✓ ')" "$(json_esc "$line")" "$idx")"
		if [ $((idx % 2)) -eq 1 ]; then
			[ "$idx" -gt 1 ] && kb="${kb},"
			row="[${btn}"
			kb="${kb}${row}"
		else
			kb="${kb},${btn}]"
		fi
	done < "$NODES_FILE"
	if [ $((idx % 2)) -eq 1 ] && [ "$idx" -gt 0 ]; then
		kb="${kb}]"
	fi
	kb="${kb}]}"
	tg_send "Группа: ${PROXY_GROUP}
Текущий узел: ${cur}
Нажмите кнопку или отправьте /proxy <номер/имя>" "$kb"
}

cmd_wol() {
	local mac="${1:-$WOL_MAC}"
	if [ -z "$mac" ]; then
		tg_send "MAC-адрес не задан. Укажите WOL_MAC в /etc/tg_bot.conf или вызовите /wol AA:BB:CC:DD:EE:FF"
		return
	fi
	if ! command -v etherwake >/dev/null 2>&1; then
		tg_send "Утилита etherwake не установлена. Выполните на роутере: apk add etherwake"
		return
	fi
	if etherwake -i "$WOL_IFACE" "$mac" >/dev/null 2>&1; then
		tg_send "Wake-on-LAN пакет отправлен на ${mac} (${WOL_IFACE})"
	else
		tg_send "Ошибка отправки Wake-on-LAN на ${mac}"
	fi
}

cmd_dl() {
	local magnet="$1" sid auth_arg="" hdr_tmp="/tmp/tr_hdr.$$" resp
	if [ -z "$magnet" ]; then
		tg_send "Использование: /dl magnet:?xt=urn:btih:... (или просто отправьте .torrent файл)"
		return
	fi
	if pidof qbittorrent-nox >/dev/null 2>&1; then
		resp="$(curl -fsSL --connect-timeout 5 --max-time 15 -X POST \
			-F "urls=${magnet}" \
			"${QBIT_URL}/api/v2/torrents/add" 2>/dev/null || true)"
		if [ "$resp" = "Ok." ] || printf '%s' "$resp" | grep -q '"success_count":[1-9]'; then
			tg_send "Торрент добавлен в qBittorrent."
		else
			tg_send "Не удалось добавить торрент в qBittorrent (${resp:-нет ответа})."
		fi
		return
	fi
	[ -n "$TR_USER" ] && auth_arg="-u ${TR_USER}:${TR_PASS}"
	curl -sS -D "$hdr_tmp" -o /dev/null --connect-timeout 5 --max-time 10 $auth_arg "$TR_URL" 2>/dev/null || true
	sid="$(awk -F': ' 'tolower($1)=="x-transmission-session-id" {gsub(/\r/,"",$2); print $2; exit}' "$hdr_tmp" 2>/dev/null)"
	rm -f "$hdr_tmp"
	if [ -z "$sid" ]; then
		tg_send "Ошибка: ни qBittorrent, ни Transmission RPC недоступны."
		return
	fi
	resp="$(curl -fsSL --connect-timeout 5 --max-time 15 $auth_arg \
		-H "X-Transmission-Session-Id: ${sid}" \
		-H 'Content-Type: application/json' \
		-d "$(printf '{"method":"torrent-add","arguments":{"filename":"%s"}}' "$(json_esc "$magnet")")" \
		"$TR_URL" 2>/dev/null)"
	if printf '%s' "$resp" | grep -q '"result":"success"'; then
		tg_send "Торрент добавлен в Transmission."
	else
		tg_send "Не удалось добавить торрент в Transmission."
	fi
}

cmd_torrents() {
	local raw out
	if ! pidof qbittorrent-nox >/dev/null 2>&1; then
		tg_send "qBittorrent не запущен."
		return
	fi
	raw="$(curl -fsSL --connect-timeout 5 --max-time 10 "${QBIT_URL}/api/v2/torrents/info" 2>/dev/null || true)"
	if [ -z "$raw" ] || [ "$raw" = "[]" ]; then
		tg_send "В qBittorrent сейчас нет активных торрентов."
		return
	fi
	out="$(printf '%s' "$raw" | awk '
	function getstr(obj, key,   pat, s, i) {
		pat = "\"" key "\":\""
		i = index(obj, pat); if (!i) return ""
		s = substr(obj, i + length(pat))
		i = index(s, "\""); if (!i) return s
		return substr(s, 1, i - 1)
	}
	function getnum(obj, key,   pat, s, m) {
		pat = "\"" key "\":"
		if (match(obj, pat "[0-9.eE+-]+")) {
			s = substr(obj, RSTART + length(pat), RLENGTH - length(pat))
			return s + 0
		}
		return 0
	}
	BEGIN { RS = "\\},\\{"; n = 0 }
	{
		n++
		if (n > 15) next
		name = getstr($0, "name")
		state = getstr($0, "state")
		prog = getnum($0, "progress") * 100
		dl = getnum($0, "dlspeed") / 1048576
		if (name != "") printf "%d. %.45s\n   %.1f%% | %.2f MB/s | %s\n", n, name, prog, dl, state
	}')"
	tg_send "Торренты qBittorrent:
${out:-пусто}"
}

handle_doc() {
	local fid="$1" fname="$2" info fpath tmpf="/tmp/tg_in.$$.torrent" resp
	case "$fname" in
		*.torrent|*.TORRENT) ;;
		*) return 0 ;;
	esac
	if ! pidof qbittorrent-nox >/dev/null 2>&1; then
		tg_send "qBittorrent не запущен — не могу добавить ${fname}."
		return 1
	fi
	info="$(tg_curl --connect-timeout 8 --max-time 15 "${API}/getFile?file_id=${fid}" 2>/dev/null || true)"
	fpath="$(printf '%s' "$info" | jsonfilter -e '@.result.file_path' 2>/dev/null || true)"
	if [ -z "$fpath" ]; then
		tg_send "Не удалось получить ссылку на файл ${fname}."
		return 1
	fi
	if ! tg_curl --connect-timeout 10 --max-time 30 -o "$tmpf" "https://api.telegram.org/file/bot${BOT_TOKEN}/${fpath}"; then
		rm -f "$tmpf"
		tg_send "Не удалось скачать ${fname} из Telegram."
		return 1
	fi
	resp="$(curl -fsSL --connect-timeout 5 --max-time 20 -X POST \
		-F "torrents=@${tmpf}" \
		-F "savepath=/mnt/seagate/downloads" \
		"${QBIT_URL}/api/v2/torrents/add" 2>/dev/null || true)"
	rm -f "$tmpf"
	if [ "$resp" = "Ok." ] || printf '%s' "$resp" | grep -q '"success_count":[1-9]'; then
		tg_send "Файл ${fname} добавлен в qBittorrent."
	else
		tg_send "Не удалось добавить ${fname} в qBittorrent (${resp:-ошибка})."
	fi
}

cmd_pause() {
	if ! pidof qbittorrent-nox >/dev/null 2>&1; then
		tg_send "qBittorrent не запущен."
		return
	fi
	if curl -fsSL --connect-timeout 5 --max-time 10 -X POST -d "hashes=all" "${QBIT_URL}/api/v2/torrents/stop" >/dev/null 2>&1 \
		|| curl -fsSL --connect-timeout 5 --max-time 10 -X POST -d "hashes=all" "${QBIT_URL}/api/v2/torrents/pause" >/dev/null 2>&1; then
		tg_send "Все торренты в qBittorrent поставлены на паузу."
	else
		tg_send "Не удалось поставить торренты на паузу."
	fi
}

cmd_resume() {
	if ! pidof qbittorrent-nox >/dev/null 2>&1; then
		tg_send "qBittorrent не запущен."
		return
	fi
	if curl -fsSL --connect-timeout 5 --max-time 10 -X POST -d "hashes=all" "${QBIT_URL}/api/v2/torrents/start" >/dev/null 2>&1 \
		|| curl -fsSL --connect-timeout 5 --max-time 10 -X POST -d "hashes=all" "${QBIT_URL}/api/v2/torrents/resume" >/dev/null 2>&1; then
		tg_send "Все торренты в qBittorrent возобновлены."
	else
		tg_send "Не удалось возобновить торренты."
	fi
}

handle_text() {
	local text="$1" cmd arg
	cmd="$(printf '%s' "$text" | awk '{print $1}')"
	arg="$(printf '%s' "$text" | sed -E 's/^[^ ]+ *//')"
	[ "$cmd" = "$arg" ] && arg=""
	case "$cmd" in
		/start|/help)
			tg_send "Команды роутера GL-MT6000:
/status — CPU, RAM, темп., Seagate, службы, Mihomo
/proxy — выбрать узел ${PROXY_GROUP}
/nas — статус диска и NAS-сервисов
/wol [MAC] — разбудить ПК по Wake-on-LAN
/dl <magnet> — добавить торрент (или просто пришли .torrent файл)
/torrents — список и прогресс закачек qBittorrent
/pause — поставить все торренты на паузу
/resume — возобновить все торренты
/reboot — перезагрузить роутер"
			;;
		/status) cmd_status ;;
		/nas) cmd_nas ;;
		/proxy) cmd_proxy "$arg" ;;
		/wol) cmd_wol "$arg" ;;
		/dl) cmd_dl "$arg" ;;
		/torrents) cmd_torrents ;;
		/pause) cmd_pause ;;
		/resume) cmd_resume ;;
		/reboot)
			if [ "$arg" = "confirm" ]; then
				tg_send "Перезагружаю роутер..."
				sync
				reboot
			else
				tg_send "Для подтверждения перезагрузки отправьте: /reboot confirm"
			fi
			;;
	esac
}

handle_cb() {
	local cbid="$1" data="$2" idx target grp_enc
	case "$data" in
		px:*)
			idx="${data#px:}"
			target="$(sed -n "${idx}p" "$NODES_FILE" 2>/dev/null)"
			if [ -n "$target" ]; then
				grp_enc="$(urlenc "$PROXY_GROUP")"
				if mihomo_put_proxy "$grp_enc" "$target"; then
					tg_answer_cb "$cbid" "Выбрано: $target"
					tg_send "Переключено [${PROXY_GROUP}] -> ${target}"
				else
					tg_answer_cb "$cbid" "Ошибка переключения"
				fi
			else
				tg_answer_cb "$cbid" "Список устарел — вызовите /proxy"
			fi
			;;
	esac
}

if [ "${1:-}" = "--test" ]; then
	if tg_send "Тестовое сообщение от GL-MT6000 (Tx Telegram Bot)."; then
		echo "OK: тестовое сообщение отправлено в chat_id=$CHAT_ID"
		exit 0
	else
		echo "ОШИБКА: не удалось отправить сообщение в Telegram API." >&2
		exit 1
	fi
fi

OFFSET=0
[ -f "$OFFSET_FILE" ] && OFFSET="$(cat "$OFFSET_FILE" 2>/dev/null || echo 0)"
case "$OFFSET" in ''|*[!0-9]*) OFFSET=0 ;; esac

while true; do
	RESP="$(tg_curl --connect-timeout 10 --max-time 35 \
		"${API}/getUpdates?timeout=25&offset=${OFFSET}&allowed_updates=%5B%22message%22,%22callback_query%22%5D" 2>/dev/null)"
	if [ -z "$RESP" ]; then
		sleep 5
		continue
	fi

	COUNT="$(printf '%s' "$RESP" | jsonfilter -e '@.result[*].update_id' 2>/dev/null | wc -l | tr -d ' ')"
	[ "$COUNT" -gt 0 ] 2>/dev/null || continue

	I=0
	while [ "$I" -lt "$COUNT" ]; do
		UID="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].update_id" 2>/dev/null)"
		if [ -n "$UID" ]; then
			OFFSET=$((UID + 1))
			echo "$OFFSET" > "$OFFSET_FILE"
		fi
		MSG_CHAT="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].message.chat.id" 2>/dev/null || true)"
		if [ -n "$MSG_CHAT" ] && [ "$MSG_CHAT" = "$CHAT_ID" ]; then
			TEXT="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].message.text" 2>/dev/null || true)"
			[ -n "$TEXT" ] && handle_text "$TEXT"
			DOC_ID="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].message.document.file_id" 2>/dev/null || true)"
			DOC_NAME="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].message.document.file_name" 2>/dev/null || true)"
			[ -n "$DOC_ID" ] && [ -n "$DOC_NAME" ] && handle_doc "$DOC_ID" "$DOC_NAME"
		fi
		CB_CHAT="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].callback_query.message.chat.id" 2>/dev/null || true)"
		if [ -n "$CB_CHAT" ] && [ "$CB_CHAT" = "$CHAT_ID" ]; then
			CB_ID="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].callback_query.id" 2>/dev/null || true)"
			CB_DATA="$(printf '%s' "$RESP" | jsonfilter -e "@.result[${I}].callback_query.data" 2>/dev/null || true)"
			[ -n "$CB_ID" ] && [ -n "$CB_DATA" ] && handle_cb "$CB_ID" "$CB_DATA"
		fi
		I=$((I + 1))
	done
done
