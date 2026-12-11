#!/bin/bash
# Gemini native API routing. The original resolver marker is preserved for compatibility.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
api_host=robinfrontend-pa.googleapis.com
resolver_file="/etc/resolver/$api_host"
relay_service=com.antigravity.bypass.russia
relay_plist="/Library/LaunchDaemons/$relay_service.plist"
expected="# GEMINI-MACOS-BYPASS
# Added to an existing Antigravity DNS relay; remove with this script's undo command.
domain $api_host
nameserver 127.0.0.1
port 53
search_order 1
timeout 5"

fail() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }
step() { printf 'STEP|%s|%s\n' "$1" "$2"; }
valid_addresses() {
  awk '/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ {
    n=split($0,a,"."); good=(n==4 && a[1]>0 && a[1]!=127 && a[1]<224)
    for(i=1;i<=n;i++) if(a[i]>255) good=0
    if(good) print $0
  }' | sort -u
}
owned_rule() { [[ -f "$resolver_file" && ! -L "$resolver_file" ]] && [[ "$(cat "$resolver_file")" == "$expected" ]]; }
relay_running() {
  local service_info
  service_info="$(/bin/launchctl print "system/$relay_service" 2>/dev/null)" || return 1
  printf '%s\n' "$service_info" | /usr/bin/grep -Eq '^[[:space:]]*pid = [0-9]+'
}
relay_addresses() { /usr/bin/dig @127.0.0.1 "$api_host" A +short +time=2 +tries=1 2>/dev/null | valid_addresses; }
system_addresses() { /usr/bin/dscacheutil -q host -a name "$api_host" | /usr/bin/awk '$1=="ip_address:" {print $2}' | valid_addresses; }
recovery_ip=31.58.216.201
recovery_present() { /usr/bin/grep -Fq 'GEMINI-RECOVERY-20261211' /etc/hosts; }
recovery_owned() {
  [[ ! -L /etc/hosts ]] || return 1
  local ag gem
  ag="$(/usr/bin/awk '/^# BEGIN ANTIGRAVITY-BYPASS-RUSSIA$/,/^# END ANTIGRAVITY-BYPASS-RUSSIA$/' /etc/hosts)"
  gem="$(/usr/bin/awk '/^# BEGIN GEMINI-RECOVERY-20261211$/,/^# END GEMINI-RECOVERY-20261211$/' /etc/hosts)"
  [[ "$ag" == "# BEGIN ANTIGRAVITY-BYPASS-RUSSIA
31.58.216.201 daily-cloudcode-pa.googleapis.com
31.58.216.201 cloudcode-pa.googleapis.com
31.58.216.201 generativelanguage.googleapis.com
31.58.216.201 aicode.googleapis.com
# END ANTIGRAVITY-BYPASS-RUSSIA" && "$gem" == "# BEGIN GEMINI-RECOVERY-20261211
31.58.216.201 robinfrontend-pa.googleapis.com
# END GEMINI-RECOVERY-20261211" ]]
}
collect_status() {
  patched=false; healthy=false; state=missing; message='Правило Gemini не установлено.'
  if recovery_present; then
    patched=true; state=conflict; message='Записи восстановления hosts изменены или конфликтуют с DNS-правилом.'
    recovery_owned || return 0
    [[ ! -e "$resolver_file" && ! -L "$resolver_file" ]] || return 0
    state=dns_mismatch; message='Маршрут hosts установлен, но системный DNS использует другой адрес.'
    if [[ "$(system_addresses)" == "$recovery_ip" ]]; then
      healthy=true; state=ready; message='Маршрут восстановления hosts установлен и активен.'
    fi
    return 0
  fi
  if ! owned_rule; then
    if [[ -e "$resolver_file" || -L "$resolver_file" ]]; then
      state=conflict; message='Найдено другое правило DNS. Оно сохранено без изменений.'
    fi
    return
  fi
  patched=true
  state=relay_down; message='Правило установлено, но DNS-сервис Antigravity не запущен.'
  relay_running || return 0
  local relay_ips system_ips address
  relay_ips="$(relay_addresses)" || relay_ips=''
  state=dns_unavailable; message='Локальный DNS-сервис не отвечает для Gemini.'
  [[ -n "$relay_ips" ]] || return 0
  system_ips="$(system_addresses)" || system_ips=''
  state=dns_mismatch; message='Системный DNS ещё не использует маршрут Gemini. Примените патч повторно.'
  while IFS= read -r address; do
    if printf '%s\n' "$relay_ips" | /usr/bin/grep -Fqx -- "$address"; then
      healthy=true; state=ready; message='Правило установлено. DNS-сервис отвечает, маршрут активен.'
      break
    fi
  done <<< "$system_ips"
}
show_status() {
  collect_status
  if [[ "${1:-}" == --json ]]; then
    # All strings are fixed literals above; no account or external data enters JSON.
    printf '{"patched":%s,"healthy":%s,"state":"%s","message":"%s"}\n' "$patched" "$healthy" "$state" "$message"
  else
    if [[ "$healthy" == true ]]; then printf 'Пропатчено\n'; else printf 'Не пропатчено / требуется проверка\n'; fi
    printf '%s\n' "$message"
  fi
}
require_admin() {
  [[ $EUID -eq 0 ]] && return
  [[ -t 0 ]] || fail 'Для установки требуется администратор. Откройте Gemini Patcher или выполните gemini-patcher apply в Терминале.'
  local script_path
  script_path="$(cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")"
  exec /usr/bin/sudo /bin/bash "$script_path" "$@"
}
flush_dns() { /usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder; }

action="${1:-status}"
case "$action" in
  --self-check)
    [[ "$(printf '%s\n' 45.131.64.204 127.0.0.1 999.1.1.1 garbage | valid_addresses)" == 45.131.64.204 ]]
    [[ "$expected" == *'nameserver 127.0.0.1'* ]]
    printf 'Backend self-check OK\n'; exit 0 ;;
  status)
    [[ $# -le 2 && ( $# -lt 2 || "$2" == --json ) ]] || fail 'Использование: gemini-patcher status [--json]'
    show_status "${2:-}"; exit 0 ;;
  apply|undo) [[ $# -le 1 ]] || fail 'Лишние аргументы.' ;;
  *) fail 'Команды: status [--json], apply, undo, open' ;;
esac
[[ "$(uname -s)" == Darwin ]] || fail 'Требуется macOS.'
recovery_helper="$(cd -- "$(dirname -- "$0")" && pwd)/recover-google-ai-macos.sh"
if recovery_present; then
  if [[ "$action" == apply ]]; then
    collect_status
    if [[ "$healthy" == true ]]; then
      step 100 'Маршрут восстановления hosts уже активен. Изменения не требуются.'
      exit 0
    fi
  fi
  [[ -f "$recovery_helper" && ! -L "$recovery_helper" ]] || fail 'Для изменения hosts-патча нужен recover-google-ai-macos.sh рядом с backend. Переустановите обновлённый Gemini Patcher.'
  require_admin "$action"
  exec /bin/bash "$recovery_helper" "$action"
fi
if [[ "$action" == apply && -f "$recovery_helper" && ! -L "$recovery_helper" ]]; then
  require_admin "$action"
  exec /bin/bash "$recovery_helper" apply
fi
require_admin "$action"
if [[ "$action" == undo && -f "$recovery_helper" && ! -L "$recovery_helper" && -f /var/db/google-ai-recovery-20261211/state.json ]]; then
  exec /bin/bash "$recovery_helper" undo
fi
step 5 'Проверка установленного правила'
if [[ -e "$resolver_file" || -L "$resolver_file" ]]; then
  owned_rule || fail 'Найдено постороннее или изменённое правило DNS. Оно не перезаписано.'
fi
if [[ "$action" == undo ]]; then
  if owned_rule; then /bin/rm -- "$resolver_file"; fi
  step 65 'Обновление системного DNS'
  flush_dns
  step 100 'Патч снят. Остальные настройки сохранены.'
  exit 0
fi
step 20 'Проверка DNS-сервиса Antigravity'
if ! relay_running; then
  [[ -f "$relay_plist" ]] || fail 'Не установлен DNS-сервис Antigravity. Восстановите его исходным обходчиком.'
  /bin/launchctl bootstrap system "$relay_plist" 2>/dev/null || true
  /bin/launchctl kickstart -k "system/$relay_service" || fail 'Не удалось запустить установленный DNS-сервис.'
  for attempt in 1 2 3 4 5; do
    relay_running && break
    /bin/sleep 1
  done
fi
relay_running || fail 'DNS-сервис не запущен.'
relay_ips=''
for attempt in 1 2 3; do
  relay_ips="$(relay_addresses)" || relay_ips=''
  [[ -n "$relay_ips" ]] && break
  /bin/sleep 1
done
[[ -n "$relay_ips" ]] || fail 'DNS-сервис не вернул адрес Gemini. Правило не изменено.'
step 50 'Применение маршрута Gemini'
if ! owned_rule; then
  /bin/mkdir -p /etc/resolver
  (umask 022; set -o noclobber; printf '%s\n' "$expected" > "$resolver_file") || fail 'Не удалось безопасно создать правило.'
  /bin/chmod 644 "$resolver_file"
fi
step 75 'Обновление системного DNS'
flush_dns
step 90 'Проверка нового маршрута'
collect_status
[[ "$healthy" == true ]] || fail "$message"
step 100 'Пропатчено. Перезапустите Gemini, если он ещё использует старое соединение.'
