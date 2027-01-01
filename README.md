# Tx — панель обхода блокировок и маршрутизации для OpenWrt

Очищенный личный форк [Zapret-Manager](https://github.com/StressOzz/Zapret-Manager) с поддержкой **OpenWrt 25.12 (`apk`)** и **OpenWrt 24.10 (`opkg`)**, без телеметрии, рекламы и тяжёлых медиа-файлов, дополненный управлением **Dual-DoH (`:5053` + `:5054`)** и **AmneziaWG 3.1 из подписки (`awg0`)** прямо из веб-интерфейса.

---

## Что внутри

- **LuCI + Web UI (`Службы → Tx` и автономная веб-панель на `:7788`)** — единая панель управления всеми сервисами.
- **Dual-DoH (Основной `:5053` + Smart DNS `:5054`)** — встроенная карточка в `Tx → DNS over HTTPS` с индикаторами обоих портов, счётчиком доменов Smart DNS, редактированием обоих URL без сброса `dnsmasq` и кнопкой обновления списка доменов.
- **AmneziaWG 3.1 из подписки (`awg0`)** — встроенная карточка в `Tx → AmneziaWG` для обновления списка узлов из подписки и переключения ядерного туннеля `awg0` в 1 клик с контролем времени `handshake`.
- **Mixomo (`Mihomo` + `Zashboard` / `MetaCubeXD` + `MagiTrickle` + `hev-socks5-tunnel`)** — политическая маршрутизация, встроенная вкладка **«Конфигурация Mihomo»** в `Tx → Mixomo` и прокси-ядро с нативной поддержкой **AmneziaWG 3.1** (`version: 3`, `kebab-case`: `header-protection-key`, `content-padding-addition`, `random-trailers`, `disable-cookies`), VLESS Reality/XHTTP/gRPC/WS, Hysteria2 и TrustTunnel без необходимости поднимать отдельный ядерный `awg0`.
- **USB / NAS (`Службы → Tx → USB / NAS`)** — встроенная страница управления внешним USB 3.0 диском (`/mnt/seagate`): прогресс-бар свободного места, кнопки **«Подключить и запустить»** (`/etc/seagate_ready.sh`) и **«Безопасно извлечь»**, статус и прямые ссылки на **qBittorrent (VueTorrent)** (`:8088`), **Transmission** (`:9091`, резервный), **TorrServer** (`:8090`, стриминг 4K для Sony BRAVIA + очистка кэша), **FileBrowser** (`:8085`), **MiniDLNA** (`:8200`, с пересканированием для 4K TV) и **Samba4** (`\\<ROUTER_IP>\Seagate`).
- **SQM CAKE и Telegram-бот (`Службы → Tx → Настройка OpenWrt`)** — карточки управления очередью `cake` (`piece_of_cake.qos`) и легковесным Telegram-ботом (`scripts/tg_bot.sh`: `/status`, `/proxy`, `/nas`, `/wol`, `/dl`, приём `.torrent`-файлов, `/torrents`, `/pause`, `/resume`, `/reboot`; автоматически ходит к `api.telegram.org` через локальный прокси Mihomo `:7890` с fallback, для `/wol` нужен пакет `apk add etherwake`).
- **Zapret2 Pro (`Службы → Tx → Zapret2`)** — карточка **«Умные стратегии (Lua circular + база AS)»**: определение провайдера/AS, загрузка стратегий из `zemidala/nfqws2-strategies` и включение авто-перебора `circular` с `--fwmark=0x40000000`.
- **Zapret / Zapret2**, **Steer (`splify2/steer`)**, **Forkozz (`sing-box`)**, **sTGWS** — модули DPI-обхода и альтернативные движки маршрутизации.

### Отличия от upstream
- Полностью вырезана телеметрия (`ZM_STATS_URL`, `/hit`, `/count`, `/geo`).
- Удалены рекламные баннеры, донат-ссылки, промо-ссылки, экран EULA и лишние медиа-файлы (~62% веса репозитория).
- Исправлен баг `sed` для `/etc/config/hev-socks5-tunnel` в `files/Mixomo/mixomo_openwrt_install.sh`.
- Исправлена детекция статуса `https-dns-proxy` в `doh_status` (учитывает `pidof https-dns-proxy` при работе Dual-DoH).
- В CLI-версии `Zapret-Manager.sh` обновлены версии и источник Zapret2 (`alex0310/zapret2-openwrt`).

---

## Быстрая установка на OpenWrt

> **Важно:** Не используйте `sh -c "$(wget -qO- ...)"` — `ZapretManager_LuCI.sh` весит ~5.3 МБ и превышает лимит `ARG_MAX` в OpenWrt `ash`. Скачивайте во временный файл `/tmp/tx.sh`.

### LuCI + Web UI (рекомендуется)
```sh
wget -qO /tmp/tx.sh https://raw.githubusercontent.com/teddyxanya/Tx/main/ZapretManager_LuCI.sh && sh /tmp/tx.sh && rm -f /tmp/tx.sh
```
После установки панель доступна:
- В LuCI: `http://<ROUTER_IP>/` → **Службы → Tx**
- Автономный Web UI: `http://<ROUTER_IP>:7788/`

### CLI (SSH-меню)
```sh
wget -qO /tmp/tx-cli.sh https://raw.githubusercontent.com/teddyxanya/Tx/main/Zapret-Manager.sh && sh /tmp/tx-cli.sh && rm -f /tmp/tx-cli.sh
```

---

## Пошаговая настройка всех компонентов

### 1. AmneziaWG 3.1 (`awg0`) и переключение узлов из подписки

1. **Установите пакеты AmneziaWG 3.1** из [`2Grey/awg-openwrt`](https://github.com/2Grey/awg-openwrt/releases) (строго под версию вашей прошивки и архитектуру, например `v25.12.7` для `aarch64_cortex-a53_mediatek_filogic`):
   ```sh
   apk add --allow-untrusted \
     /tmp/kmod-amneziawg_*.apk \
     /tmp/amneziawg-tools_*.apk \
     /tmp/luci-proto-amneziawg_*.apk \
     /tmp/luci-i18n-amneziawg-ru_*.apk
   ```
   Проверьте загрузку модуля ядра: `lsmod | grep amneziawg` и `awg --version`.
2. **Установите скрипт синхронизации `/etc/awg3_sync.sh`** (`chmod +x /etc/awg3_sync.sh`), который поддерживает три режима:
   - `sh /etc/awg3_sync.sh --refresh` — забирает список AWG 3.1 узлов из подписки в `/etc/awg3_nodes.yaml` (`chmod 600`);
   - `sh /etc/awg3_sync.sh --list` — выводит доступные узлы по одному в строке;
   - `sh /etc/awg3_sync.sh "<имя узла>"` — применяет параметры AWG 3.1 к интерфейсу UCI `network.awg0`, сохраняет имя узла в `network.awg0.description`, выполняет `ifup awg0` и проверяет `handshake`.
3. **Управляйте туннелем в 1 клик из UI:** откройте **Tx → AmneziaWG → «AWG 3.1 из подписки (awg0)»**, нажмите **«Обновить список»**, выберите нужный сервер из выпадающего списка и нажмите **«Переключить узел»**.

---

### 2. Mixomo (`Mihomo` + `Zashboard` + `MagiTrickle` + `hev-socks5-tunnel`)

1. Установите **Mixomo** через **Tx → Mixomo → Установить** (или `files/Mixomo/mixomo_openwrt_install.sh`).
2. Проверьте версию ядра: `mihomo -v` (нужна **`>= v1.19.36`** для нативных `trusttunnel`, `vless xhttp`, `hysteria2` и **нативного AmneziaWG 3.1** с `kebab-case`-ключами в `amnezia-wg-option`: `version: 3`, `header-protection-key`, `content-padding-addition`, `random-trailers`, `disable-cookies`).
3. Настройте **`/etc/mihomo/config.yaml`** (удобно править во встроенной вкладке **`Tx → Mixomo → Конфигурация Mihomo`**):
   - **`routing-mark: 1073741824`** (`0x40000000`) — обязательно, чтобы исходящий трафик Mihomo не попадал в `Zapret2` (`NFQUEUE 300`).
   - **`dns.enhanced-mode: redir-host`** — для корректной совместной работы с `MagiTrickle` + `hev-socks5-tunnel` (без `fake-ip`).
   - **Две подписки в `proxy-providers` (с нативным AmneziaWG 3.1 `&awg=1` — отдельный ядерный `awg0` не требуется):**
     ```yaml
     proxy-providers:
       sub-eu:
         type: http
         url: "<SUB_URL>"
         path: ./proxy_providers/sub_eu.yaml
         interval: 3600
         health-check: { enable: true, url: "https://www.gstatic.com/generate_204", interval: 300 }
       sub-e0f:
         type: http
         url: "https://<YOUR_SUB_DOMAIN>/mihomo?token=<SUB_TOKEN>&awg=1"
         path: ./proxy_providers/sub_e0f.yaml
         interval: 1800
         health-check: { enable: true, url: "https://www.gstatic.com/generate_204", interval: 300 }

     proxy-groups:
       - name: "⚡ AUTO-SPEED"
         type: url-test
         url: "https://www.gstatic.com/generate_204"
         interval: 300
         tolerance: 50
         use:
           - sub-eu
           - sub-e0f
       - name: "🛡️ AmneziaWG 3.1"
         type: url-test
         url: "https://www.gstatic.com/generate_204"
         interval: 300
         tolerance: 50
         use:
           - sub-e0f
         filter: "(?i)AWG"
     ```
4. Примените конфиг и перезапустите ядро:
   ```sh
   mihomo -t -f /etc/mihomo/config.yaml && /etc/init.d/mihomo restart
   ```
5. **Обязательно добавьте постоянную зону `mihomo` в фаервол `fw4` (`/etc/config/firewall`)**, иначе после перезагрузки роутера `fw4` (`policy drop` / `handle_reject`) заблокирует весь трафик `MagiTrickle → Mihomo` (Telegram, нейронки, YouTube и др.):
   ```sh
   uci set firewall.mihomo=zone
   uci set firewall.mihomo.name='mihomo'
   uci add_list firewall.mihomo.network='Mihomo'
   uci set firewall.mihomo.input='REJECT'
   uci set firewall.mihomo.output='ACCEPT'
   uci set firewall.mihomo.forward='DROP'
   uci set firewall.mihomo.masq='1'
   uci set firewall.mihomo.mtu_fix='1'
   uci set firewall.lan_mihomo=forwarding
   uci set firewall.lan_mihomo.src='lan'
   uci set firewall.lan_mihomo.dest='mihomo'
   uci commit firewall
   /etc/init.d/firewall restart
   ```
   Проверка:
   ```sh
   nft list chain inet fw4 forward_lan | grep mihomo
   nft list chain inet fw4 srcnat | grep Mihomo
   ```
6. Откройте **Zashboard**: `http://<ROUTER_IP>:9090/ui/` (при необходимости введите API-секрет из поля `secret` в `/etc/mihomo/config.yaml`).

---

### 3. Tailscale + Shadowrocket (удалённый доступ и прокси с телефона)

1. Включите **Tailscale** через **Tx → Tailscale** (или `apk add tailscale`), авторизуйте роутер и включите **Exit Node** (`tailscale up --advertise-routes=192.168.1.0/24 --advertise-exit-node --accept-dns=false`), добавив интерфейс `tailscale` в зону `lan` firewall.
2. **Подключение со смартфона (iPhone / Shadowrocket):**
   - **Вариант A (Shadowrocket через Mihomo роутера):** при включённом Tailscale добавьте в Shadowrocket прокси **SOCKS5** или **HTTP** с адресом `<TAILSCALE_ROUTER_IP>` и портом **`7890`** (без авторизации) — трафик пойдёт через группы и правила Mihomo роутера.
   - **Вариант B (весь трафик через роутер):** выберите роутер как **Exit Node** в приложении Tailscale.
3. **Удалённое управление панелями по Tailscale:**
   - LuCI: `http://<TAILSCALE_ROUTER_IP>/`
   - Tx Web UI: `http://<TAILSCALE_ROUTER_IP>:7788/`
   - Zashboard: `http://<TAILSCALE_ROUTER_IP>:9090/ui/`

---

### 4. Dual-DoH (`:5053` Основной DoH + `:5054` Smart DNS)

Схема разделяет обычный DNS (быстрый чистый DoH на `127.0.0.1:5053`, например Yandex DoH) и Smart DNS (на `127.0.0.1:5054`) для точечного списка доменов через `dnsmasq`:

1. Установите `https-dns-proxy` и откройте **Tx → DNS over HTTPS → «Dual-DoH (Основной :5053 + Smart DNS :5054)»**.
2. Впишите оба адреса и нажмите **«Сохранить Dual-DoH»**:
   - **Основной DoH (`:5053`):** `https://common.dot.dns.yandex.net/dns-query` (или любой другой DoH-сервер).
   - **Smart DNS DoH (`:5054`):** `https://<SMARTDNS_DOH_HOST>/dns-query/<SMARTDNS_TOKEN>`.
   Панель обновит `@https-dns-proxy[0]` и `@https-dns-proxy[1]` и перезапустит `https-dns-proxy` + `dnsmasq`, не трогая соседний инстанс и конфиги в `/etc/dnsmasq.d/`.
3. Установите скрипт обновления доменов `scripts/smartdns_eof_update.sh` в `/etc/smartdns_eof_update.sh` (`chmod +x /etc/smartdns_eof_update.sh`), который формирует `/etc/dnsmasq.d/smartdns_eof.conf` (`server=/<domain>/127.0.0.1#5054`), автоматически добавляет обязательные домены Google AI / BotGuard (`clients6.google.com`, `jnn-pa.googleapis.com`, `firebaseinstallations.googleapis.com`) для предотвращения ошибки региона `1060` в Gemini и исключает домены Steam (`steam*`, `valvesoftware.com`), чтобы Steam работал единым прямым каналом без раздвоения локации. Добавьте его в cron (`crontab -e`):
   ```cron
   30 4 * * * /etc/smartdns_eof_update.sh >/dev/null 2>&1
   ```
4. **Запретите `https-dns-proxy` перезаписывать `dnsmasq` при перезагрузке** (иначе после ребута `:5054` попадает в глобальный `dhcp.@dnsmasq[0].server` рядом с `:5053`):
   ```sh
   uci set https-dns-proxy.config.dnsmasq_config_update='-'
   uci commit https-dns-proxy
   uci -q del_list dhcp.@dnsmasq[0].server='127.0.0.1#5054'
   uci -q del_list dhcp.@dnsmasq[0].doh_server='127.0.0.1#5054'
   uci commit dhcp
   /etc/init.d/dnsmasq restart
   grep '^server=' /var/etc/dnsmasq.conf.*
   ```
   (В новых версиях `Tx` функция `doh_dual_set` делает это автоматически при сохранении Dual-DoH.)
5. В любой момент нажимайте **«Обновить список Smart DNS»** прямо в карточке Dual-DoH — отобразится актуальное количество доменов.

---

### 5. Zapret2 и MagiTrickle: важные правила совместимости

- **Hardware / Software Flow Offloading должен быть ВЫКЛЮЧЕН** (`uci show firewall | grep offload`), иначе пакеты обходят `nftables`/`NFQUEUE` и **Zapret2** / **MagiTrickle** перестают перехватывать трафик.
- **Установите `iptables-mod-nfqueue`** (`apk add iptables-mod-nfqueue && /etc/init.d/magitrickle restart`), чтобы **MagiTrickle** перехватывал DNS-ответы в нативном режиме `NFQUEUE queue=3553` и не ломался после рестартов `firewall` из-за правила `https-dns-proxy` (`redirect to :53`).
- **При использовании Smart DNS (`:5054`)** отключите в **MagiTrickle** пересекающиеся группы (`Google AI`, `GeoBlock` и пересекающиеся AI-домены), чтобы Smart DNS-домены не заворачивались повторно в Mihomo (`hev-socks5-tunnel`). Дополнительно в `/etc/mihomo/config.yaml` рекомендуется добавить страховку, чтобы `sniffer.override-destination: true` не подменял IP Smart DNS-прокси на SNI-домен:
  ```yaml
  sniffer:
    skip-dst-address:
      - "<SMARTDNS_PROXY_IP>/32"

  rules:
    - IP-CIDR,<SMARTDNS_PROXY_IP>/32,DIRECT,no-resolve
  ```
- Если установлен **sTGWS** (TG WS Proxy), направляйте домены Telegram в `DIRECT` в Mihomo — перехват Telegram возьмёт на себя локальный прокси.

---

### 6. USB / NAS (Seagate 4 TB: торренты, облако, SMB и DLNA для 4K TV)

Встроенная страница **`Tx → USB / NAS`** (доступна в LuCI и в Web UI `:7788`) управляет внешним USB 3.0 диском (`/mnt/seagate`) и всеми NAS-сервисами:
- **Подключение / безопасное извлечение:** кнопка **«Подключить и запустить»** вызывает `/etc/seagate_ready.sh` (монтирует диск, создаёт папки и запускает сервисы); кнопка **«Безопасно извлечь»** корректно останавливает все 4 службы, выполняет `sync` и размонтирует `/mnt/seagate`.
- **Прямые ссылки (автоматически подстраиваются под LAN IP и Tailscale):**
  - **Transmission (`http://<ROUTER_IP>:9091/`)** — торрент-клиент с веб-интерфейсом.
  - **FileBrowser (`http://<ROUTER_IP>:8085/`)** — личное облако и файловый менеджер.
  - **MiniDLNA (`http://<ROUTER_IP>:8200/`)** — DLNA-сервер для **Sony BRAVIA 4K** и Smart TV (с кнопкой полного пересканирования медиатеки).
  - **Samba4 (`\\<ROUTER_IP>\Seagate`)** — сетевой диск SMB для Windows/macOS (для плавного 4K по сети рекомендуется включить `use sendfile = yes`, `aio read size = 0`, `aio write size = 0` в `/etc/samba/smb.conf.template`).
- **Защита флеша `/overlay`:** при смонтированном диске выполните `chmod 0555 /overlay/upper/mnt/seagate`, чтобы при отключённом USB-диске торренты не писались во внутреннюю память роутера.

---

### 7. Вспомогательные скрипты (`scripts/`)

Все скрипты лежат прямо в этом репозитории и ставятся на роутер в `/etc/`:

| Скрипт | Назначение |
|---|---|
| `scripts/awg3_sync.sh` | Синхронизация и переключение узлов AmneziaWG 3.1 (`awg0`) из подписки. |
| `scripts/smartdns_eof_update.sh` | Обновление `/etc/dnsmasq.d/smartdns_eof.conf` (`:5054`) с автодобавлением `clients6`/`jnn-pa`/`firebaseinstallations` и исключением Steam. |
| `scripts/qbittorrent_setup.sh` | Установка **qBittorrent-nox** (ARM64 static) + **VueTorrent UI** (`:8088`, бинарник/конфиг на `/mnt/seagate/.qbittorrent`). |
| `scripts/torrserver_setup.sh` | Установка **TorrServer** (`linux-arm64`, `:8090`, кэш на `/mnt/seagate/.torrserver`). |
| `scripts/sqm_cake_setup.sh` | Настройка **SQM CAKE** (`piece_of_cake.qos`, `overhead=44`) против bufferbloat. |
| `scripts/tg_bot.sh` / `scripts/tg_bot_setup.sh` | Легковесный Telegram-бот (BusyBox `ash` + `curl` + `jsonfilter`): `/status`, `/proxy`, `/nas`, `/wol`, `/dl`, `.torrent`-файлы, `/torrents`, `/pause`, `/resume`, `/reboot`. |
| `scripts/zapret2_upgrade.sh` | Помощник **Zapret2**: определение AS, база `zemidala/nfqws2-strategies`, Lua `circular` с `--fwmark=0x40000000`. |

---

## Диагностика после перезагрузки (памятка)

### Быстрая проверка на роутере (SSH)
```sh
nft list chain inet fw4 forward_lan | grep -E "mihomo|accept_to"
nft list chain inet fw4 srcnat | grep -E "Mihomo|srcnat_mihomo"
grep '^server=' /var/etc/dnsmasq.conf.*
iptables -t mangle -S MT_ROUTING | head -n 5
nft list tables | grep zapret2
```
Ожидаемо: в `fw4` есть `accept_to_mihomo` и `srcnat_mihomo`; глобальный `server=` в `dnsmasq` — только `127.0.0.1#5053` (+ канарейки iCloud/Mozilla), а Smart DNS (`:5054`) работает строго через `/etc/dnsmasq.d/smartdns_eof.conf`; цепочка `MT_ROUTING` и таблица `inet zapret2` присутствуют.

### Структура правил MagiTrickle (`groups` vs `subscriptions`)
Если в `MagiTrickle` на вкладке групп видна только одна группа (например, **`Свои сайты`**) — **остальные правила не пропали**:
- Пользовательские правила лежат в разделе **`groups:`** (`/api/v1/groups`).
- Подключаемые списки/подписки (**`Telegram`**, **`Telegram (CIDR)`**, **`Google AI`**, **`GeoBlock (от GeoHide)`**, **`CloudFlare (CIDR)`**, **`Block (Russia Inside от ITDog)`**, **`Google Play`**, **`Supercell`**, **`Roblox`**, **`Roblox (CIDR)`**) лежат в разделе **`subscriptions:`** (`/api/v1/subscriptions` — отдельная вкладка в UI MagiTrickle) файла `/etc/magitrickle/state/config.yaml`.

### Подключение к `192.168.1.1` по кабелю, не теряя интернет с Wi-Fi (Windows)
Если на основном роутере пропал интернет/DNS и нужно подключиться к нему кабелем, оставив рабочий интернет на Wi-Fi (PowerShell от имени администратора):
```powershell
# Посмотреть индексы интерфейсов
Get-NetIPInterface -AddressFamily IPv4 | Select-Object InterfaceAlias, InterfaceIndex, InterfaceMetric

# Оставить интернет на Wi-Fi (метрика 10), кабель — только для локальной сети 192.168.1.x (метрика 500)
Set-NetIPInterface -InterfaceIndex <WIFI_IDX> -AddressFamily IPv4 -InterfaceMetric 10
Set-NetIPInterface -InterfaceIndex <ETH_IDX>  -AddressFamily IPv4 -InterfaceMetric 500

# После починки роутера вернуть всё обратно на авто + сбросить ручной DNS
Set-DnsClientServerAddress -InterfaceIndex <ETH_IDX> -ResetServerAddresses
Set-NetIPInterface -InterfaceIndex <WIFI_IDX> -AddressFamily IPv4 -AutomaticMetric Enabled
Set-NetIPInterface -InterfaceIndex <ETH_IDX>  -AddressFamily IPv4 -AutomaticMetric Enabled
Clear-DnsClientCache
```

---

## Обновление форка из upstream

Чтобы подтянуть новые исправления из оригинального репозитория `StressOzz/Zapret-Manager`:
```sh
git remote add upstream https://github.com/StressOzz/Zapret-Manager.git   # один раз
git fetch upstream
git merge upstream/main
```
После слияния проверьте синтаксис всех скриптов (`sh -n`) и отсутствие телеметрии/рекламы перед `git push origin main`.

---

## Лицензия

Основано на [StressOzz/Zapret-Manager](https://github.com/StressOzz/Zapret-Manager) (Apache-2.0, см. `LICENSE` и `NOTICE`).
