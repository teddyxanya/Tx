#!/bin/sh
# =====================================================================
# Zapret2 (nfqws2) upgrade helper:
#   - Provider AS detection + zemidala/nfqws2-strategies lookup
#   - Lua circular auto-failover strategy profile (--fwmark=0x40000000)
# Deploy to router: /etc/zapret2_upgrade.sh
# Usage:
#   sh /etc/zapret2_upgrade.sh --as-info
#   sh /etc/zapret2_upgrade.sh --as-info-json
#   sh /etc/zapret2_upgrade.sh --apply-circular
#   sh /etc/zapret2_upgrade.sh --apply-as [AS_NUM]
# =====================================================================
set -u

REPO_RAW="https://raw.githubusercontent.com/zemidala/nfqws2-strategies/main"
BACKUP_DIR="/etc/zapret2_backups"
LUA_DIR=""
for d in /opt/zapret2/lua /usr/share/zapret2/lua; do
	[ -d "$d" ] && { LUA_DIR="$d"; break; }
done

esc() {
	printf '%s' "$1" | awk '{
		gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\r/, "")
		if (NR > 1) printf " "; printf "%s", $0
	}'
}

detect_as() {
	IP=""; ORG=""; AS_NUM=""
	RAW="$(curl -fsSL --connect-timeout 6 --max-time 10 'https://ipinfo.io/json' 2>/dev/null || true)"
	if [ -n "$RAW" ]; then
		IP="$(printf '%s' "$RAW" | jsonfilter -e '@.ip' 2>/dev/null || true)"
		ORG="$(printf '%s' "$RAW" | jsonfilter -e '@.org' 2>/dev/null || true)"
		AS_NUM="$(printf '%s' "$ORG" | grep -oE 'AS[0-9]+' | head -n 1 | tr -d 'AS')"
	fi
	if [ -z "$AS_NUM" ]; then
		RAW2="$(curl -fsSL --connect-timeout 6 --max-time 10 'http://ip-api.com/json/?fields=query,as,isp' 2>/dev/null || true)"
		if [ -n "$RAW2" ]; then
			IP="$(printf '%s' "$RAW2" | jsonfilter -e '@.query' 2>/dev/null || true)"
			ORG="$(printf '%s' "$RAW2" | jsonfilter -e '@.as' 2>/dev/null || true)"
			AS_NUM="$(printf '%s' "$ORG" | grep -oE 'AS[0-9]+' | head -n 1 | tr -d 'AS')"
		fi
	fi
}

backup_z2() {
	mkdir -p "$BACKUP_DIR"
	TS="$(date +%Y%m%d-%H%M%S)"
	if [ -f /etc/config/zapret2 ]; then
		cp -f /etc/config/zapret2 "$BACKUP_DIR/zapret2.uci.$TS.bak"
	fi
	if [ -f /opt/zapret2/config ]; then
		cp -f /opt/zapret2/config "$BACKUP_DIR/zapret2.config.$TS.bak"
	fi
}

apply_nfqws2_opts() {
	OPTS="$1"
	backup_z2
	if [ -f /etc/config/zapret2 ] && uci -q show zapret2.config >/dev/null 2>&1; then
		uci set "zapret2.config.NFQWS2_OPT=$OPTS"
		uci commit zapret2
	elif [ -f /opt/zapret2/config ]; then
		# Save generated block in a dedicated file and note in stdout
		printf '%s\n' "$OPTS" > /opt/zapret2/tx_strategy.opts
		if grep -q '^NFQWS2_OPT=' /opt/zapret2/config; then
			cp -f /opt/zapret2/config /tmp/z2_cfg.$$
			awk -v o="$OPTS" 'BEGIN{done=0} /^NFQWS2_OPT=/{if(!done){print "NFQWS2_OPT=\"" o "\""; done=1; next}} {print}' /tmp/z2_cfg.$$ > /opt/zapret2/config
			rm -f /tmp/z2_cfg.$$
		else
			printf '\nNFQWS2_OPT="%s"\n' "$OPTS" >> /opt/zapret2/config
		fi
	else
		mkdir -p "$BACKUP_DIR"
		printf '%s\n' "$OPTS" > "$BACKUP_DIR/last_generated.opts"
		echo "ОШИБКА: не найден /etc/config/zapret2 или /opt/zapret2/config. Параметры сохранены в $BACKUP_DIR/last_generated.opts" >&2
		return 1
	fi
	if [ -x /etc/init.d/zapret2 ]; then
		/etc/init.d/zapret2 restart
	fi
	return 0
}

case "${1:-}" in
	--as-info|--as-info-json)
		detect_as
		HAS_CIRC=false
		[ -n "$LUA_DIR" ] && [ -f "$LUA_DIR/zapret-auto.lua" ] && HAS_CIRC=true
		STRAT_URL=""
		STRAT_FOUND=false
		STRAT_COUNT=0
		TOP_STRAT=""
		if [ -n "$AS_NUM" ]; then
			STRAT_URL="${REPO_RAW}/AS${AS_NUM}.json"
			SJSON="$(curl -fsSL --connect-timeout 6 --max-time 12 "$STRAT_URL" 2>/dev/null || true)"
			if [ -n "$SJSON" ]; then
				STRAT_FOUND=true
				STRAT_COUNT="$(printf '%s' "$SJSON" | jsonfilter -e '@.strategies[*].name' 2>/dev/null | wc -l | tr -d ' ')"
				[ "$STRAT_COUNT" -gt 0 ] 2>/dev/null || STRAT_COUNT="$(printf '%s' "$SJSON" | jsonfilter -e '@[*]' 2>/dev/null | wc -l | tr -d ' ')"
				TOP_STRAT="$(printf '%s' "$SJSON" | jsonfilter -e '@.strategies[0].name' 2>/dev/null || printf '%s' "$SJSON" | jsonfilter -e '@[0].name' 2>/dev/null || true)"
			fi
		fi
		if [ "${1:-}" = "--as-info-json" ]; then
			printf '{"ok":true,"ip":"%s","as_num":"%s","org":"%s","has_circular":%s,"lua_dir":"%s","as_found":%s,"as_count":%s,"top_strategy":"%s","url":"%s"}\n' \
				"$(esc "$IP")" "$(esc "$AS_NUM")" "$(esc "$ORG")" "$HAS_CIRC" "$(esc "$LUA_DIR")" \
				"$STRAT_FOUND" "${STRAT_COUNT:-0}" "$(esc "$TOP_STRAT")" "$(esc "$STRAT_URL")"
		else
			echo "IP: ${IP:-не определён}"
			echo "Провайдер: ${ORG:-не определён} (AS${AS_NUM:-?})"
			echo "Lua circular (zapret-auto.lua): $HAS_CIRC (${LUA_DIR:-не найден})"
			if [ "$STRAT_FOUND" = "true" ]; then
				echo "Найдено в zemidala/nfqws2-strategies: да (${STRAT_COUNT} шт.), топ: ${TOP_STRAT:-n/a}"
				echo "URL: $STRAT_URL"
			else
				echo "Найдено в zemidala/nfqws2-strategies: нет (можно использовать --apply-circular)"
			fi
		fi
		;;

	--apply-circular)
		if [ -z "$LUA_DIR" ] || [ ! -f "$LUA_DIR/zapret-auto.lua" ]; then
			echo "ОШИБКА: не найден zapret-auto.lua (/opt/zapret2/lua или /usr/share/zapret2/lua)." >&2
			exit 1
		fi
		CIRC_OPTS="--fwmark=0x40000000 \
--lua-init=@${LUA_DIR}/zapret-lib.lua \
--lua-init=@${LUA_DIR}/zapret-antidpi.lua \
--lua-init=@${LUA_DIR}/zapret-auto.lua \
--filter-tcp=443 --filter-l7=tls --payload=tls_client_hello \
--lua-desync=circular:fails=3:time=60:reset=1:strategy=1 \
--lua-desync=fake:blob=fake_default_tls:tcp_md5:tcp_seq=-10000:strategy=1 \
--lua-desync=multidisorder:pos=1,midsld:strategy=1 \
--lua-desync=multisplit:pos=1,midsld:seqovl=654:strategy=2 \
--lua-desync=hostfakesplit:midhost=midsld:strategy=3 \
--lua-desync=fake:blob=fake_default_tls:ip_ttl=4:strategy=4 \
--lua-desync=multidisorder:pos=2,midsld:strategy=4 \
--new \
--filter-udp=443 --filter-l7=quic --payload=quic_initial \
--lua-desync=fake:blob=quic_initial_www_google_com:repeats=6"
		apply_nfqws2_opts "$CIRC_OPTS" || exit 1
		echo "OK: применён профиль Lua circular (4 стратегии авто-перебора TCP 443 + QUIC fake) с --fwmark=0x40000000."
		;;

	--apply-as)
		REQ_AS="$(printf '%s' "${2:-}" | tr -cd '0-9')"
		if [ -z "$REQ_AS" ]; then
			detect_as
			REQ_AS="$AS_NUM"
		fi
		if [ -z "$REQ_AS" ]; then
			echo "ОШИБКА: не удалось определить номер AS. Передайте вручную: --apply-as 12345" >&2
			exit 1
		fi
		SURL="${REPO_RAW}/AS${REQ_AS}.json"
		SJSON="$(curl -fsSL --connect-timeout 8 --max-time 15 "$SURL" 2>/dev/null || true)"
		if [ -z "$SJSON" ]; then
			echo "ОШИБКА: профиль AS${REQ_AS}.json не найден в zemidala/nfqws2-strategies. Используйте --apply-circular." >&2
			exit 1
		fi
		mkdir -p "$BACKUP_DIR"
		printf '%s\n' "$SJSON" > "$BACKUP_DIR/AS${REQ_AS}.json"
		RAW_ARGS="$(printf '%s' "$SJSON" | jsonfilter -e '@.strategies[0].args' 2>/dev/null || printf '%s' "$SJSON" | jsonfilter -e '@[0].args' 2>/dev/null || printf '%s' "$SJSON" | jsonfilter -e '@.strategies[0].params' 2>/dev/null || true)"
		if [ -z "$RAW_ARGS" ]; then
			echo "ОШИБКА: файл AS${REQ_AS}.json скачан в $BACKUP_DIR/AS${REQ_AS}.json, но поле args пустое/неизвестного формата." >&2
			exit 1
		fi
		case "$RAW_ARGS" in
			*--fwmark=0x40000000*) FINAL_OPTS="$RAW_ARGS" ;;
			*) FINAL_OPTS="--fwmark=0x40000000 $RAW_ARGS" ;;
		esac
		apply_nfqws2_opts "$FINAL_OPTS" || exit 1
		echo "OK: применена топ-стратегия для AS${REQ_AS} (бэкап в $BACKUP_DIR, добавлен --fwmark=0x40000000)."
		;;

	*)
		echo "Использование: $0 {--as-info|--as-info-json|--apply-circular|--apply-as [AS_NUM]}"
		exit 1
		;;
esac
