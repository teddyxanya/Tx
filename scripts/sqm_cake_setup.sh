#!/bin/sh
# =====================================================================
# SQM CAKE (anti-bufferbloat) setup script for GL.iNet GL-MT6000
# OpenWrt 25.12.7 (apk) / 24.10 (opkg)
# Deploy to router: /etc/sqm_cake_setup.sh
# Usage: sh /etc/sqm_cake_setup.sh [DOWNLOAD_MBPS] [UPLOAD_MBPS] [IFACE] [--disable-offload]
# =====================================================================
set -u

DL_MBPS="450"
UL_MBPS="450"
IFACE=""
DISABLE_OFFLOAD=0

POS=0
for arg in "$@"; do
	case "$arg" in
		--disable-offload) DISABLE_OFFLOAD=1 ;;
		*)
			POS=$((POS + 1))
			case "$POS" in
				1) DL_MBPS="$arg" ;;
				2) UL_MBPS="$arg" ;;
				3) IFACE="$arg" ;;
			esac
			;;
	esac
done

case "$DL_MBPS" in ''|*[!0-9]*) echo "ОШИБКА: некорректный DOWNLOAD_MBPS: $DL_MBPS" >&2; exit 1 ;; esac
case "$UL_MBPS" in ''|*[!0-9]*) echo "ОШИБКА: некорректный UPLOAD_MBPS: $UL_MBPS" >&2; exit 1 ;; esac

if [ ! -x /etc/init.d/sqm ]; then
	echo "==> Устанавливаем sqm-scripts и luci-app-sqm..."
	if command -v apk >/dev/null 2>&1; then
		apk update && apk add sqm-scripts luci-app-sqm
	elif command -v opkg >/dev/null 2>&1; then
		opkg update && opkg install sqm-scripts luci-app-sqm
	else
		echo "ОШИБКА: не найден apk/opkg." >&2
		exit 1
	fi
fi

if [ -z "$IFACE" ]; then
	if command -v ubus >/dev/null 2>&1 && command -v jsonfilter >/dev/null 2>&1; then
		WAN_JSON="$(ubus call network.interface.wan status 2>/dev/null || true)"
		IFACE="$(printf '%s' "$WAN_JSON" | jsonfilter -e '@.l3_device' 2>/dev/null || true)"
		[ -n "$IFACE" ] || IFACE="$(printf '%s' "$WAN_JSON" | jsonfilter -e '@.device' 2>/dev/null || true)"
	fi
	[ -n "$IFACE" ] || IFACE="$(uci -q get network.wan.device || true)"
	[ -n "$IFACE" ] || IFACE="eth1"
fi

SW_OFF="$(uci -q get firewall.@defaults[0].flow_offloading || echo 0)"
HW_OFF="$(uci -q get firewall.@defaults[0].flow_offloading_hw || echo 0)"
if [ "$SW_OFF" = "1" ] || [ "$HW_OFF" = "1" ]; then
	if [ "$DISABLE_OFFLOAD" -eq 1 ]; then
		echo "==> Отключаем Software/Hardware Flow Offloading для работы SQM/Zapret2..."
		uci set firewall.@defaults[0].flow_offloading='0'
		uci set firewall.@defaults[0].flow_offloading_hw='0'
		uci commit firewall
		/etc/init.d/firewall restart >/dev/null 2>&1 || true
	else
		echo "ВНИМАНИЕ: включён Flow Offloading (sw=$SW_OFF hw=$HW_OFF) — он несовместим с SQM CAKE и Zapret2."
		echo "          Запустите с флагом --disable-offload или отключите в LuCI → Network → Firewall."
	fi
fi

DL_KBIT=$((DL_MBPS * 1000))
UL_KBIT=$((UL_MBPS * 1000))

SECT="$(uci -q show sqm | awk -F'[.=]' '/=queue$/ {print $2; exit}')"
if [ -z "$SECT" ]; then
	SECT="eth1"
	uci set "sqm.$SECT=queue"
fi

echo "==> Настраиваем sqm.$SECT на интерфейсе $IFACE ($DL_MBPS/$UL_MBPS Мбит/с, cake/piece_of_cake.qos)..."
uci set "sqm.$SECT.enabled=1"
uci set "sqm.$SECT.interface=$IFACE"
uci set "sqm.$SECT.download=$DL_KBIT"
uci set "sqm.$SECT.upload=$UL_KBIT"
uci set "sqm.$SECT.qdisc=cake"
uci set "sqm.$SECT.script=piece_of_cake.qos"
uci set "sqm.$SECT.qdisc_advanced=1"
uci set "sqm.$SECT.squash_dscp=1"
uci set "sqm.$SECT.squash_ingress=1"
uci set "sqm.$SECT.ingress_ecn=ECN"
uci set "sqm.$SECT.egress_ecn=NOECN"
uci set "sqm.$SECT.iqdisc_opts=nat dual-dsthost ingress"
uci set "sqm.$SECT.eqdisc_opts=nat dual-srchost ack-filter"
uci set "sqm.$SECT.linklayer=ethernet"
uci set "sqm.$SECT.overhead=44"
uci set "sqm.$SECT.debug_logging=0"
uci set "sqm.$SECT.verbosity=5"
uci commit sqm

/etc/init.d/sqm enable >/dev/null 2>&1 || true
/etc/init.d/sqm restart

echo "==> SQM CAKE включён на $IFACE ($DL_KBIT / $UL_KBIT kbit/s)."
