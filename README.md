# Tx — панель обхода блокировок и маршрутизации для OpenWrt

Очищенный личный форк [Zapret-Manager](https://github.com/StressOzz/Zapret-Manager) с поддержкой **OpenWrt 25.12 (`apk`)** и **OpenWrt 24.10 (`opkg`)**, без телеметрии, рекламы и лишних медиа-файлов.

## Что внутри

- **Mixomo (`Mihomo` + `MagiTrickle` + `hev-socks5-tunnel` + `Zashboard` / `MetaCubeXD`)** — политическая маршрутизация и прокси-ядро Mihomo (VLESS Reality/XHTTP/gRPC/WS, Hysteria2, TrustTunnel, WireGuard/AWG) с исправленным `sed` для `hev-socks5-tunnel`.
- **AmneziaWG 3.1** — установка предсобранных модулей ядра и утилит из `2Grey/awg-openwrt` (`.apk` / `.ipk`).
- **Zapret / Zapret2** — DPI-обход, в CLI-версии переведён на актуальные релизы `alex0310/zapret2-openwrt` (`25.12` `apk` / `24.10` `ipk`).
- **Steer (`splify2/steer`)** и **Forkozz (`sing-box` / `netshift`)** — альтернативные движки маршрутизации.
- **DoH / DNS** — шифрованный DNS и управление списками доменов/хостов.
- **LuCI + Web UI** — веб-интерфейс в LuCI (`Службы → Tx`) и автономная веб-панель.

## Отличия от upstream

- Полностью вырезана телеметрия (`ZM_STATS_URL`, `/hit`, `/count`, `/geo`).
- Удалены рекламные баннеры, донат-ссылки, промо-ссылки Telegram, страница благодарностей и экран EULA.
- Удалены тяжёлые неиспользуемые ассеты (`docs/`, `wait.mp4`, старые конфиги — репозиторий уменьшен на ~62%).
- Исправлен баг `sed` в `files/Mixomo/mixomo_openwrt_install.sh` и обновлены версии/источник Zapret2 в `Zapret-Manager.sh`.

## Установка на OpenWrt

### LuCI + Web UI (рекомендуется)
```sh
wget -qO /tmp/tx.sh https://raw.githubusercontent.com/teddyxanya/Tx/main/ZapretManager_LuCI.sh && sh /tmp/tx.sh && rm -f /tmp/tx.sh
```

### CLI (SSH-меню)
```sh
wget -qO /tmp/tx-cli.sh https://raw.githubusercontent.com/teddyxanya/Tx/main/Zapret-Manager.sh && sh /tmp/tx-cli.sh && rm -f /tmp/tx-cli.sh
```

## Лицензия

Основано на [StressOzz/Zapret-Manager](https://github.com/StressOzz/Zapret-Manager) (Apache-2.0, см. `LICENSE` и `NOTICE`).
