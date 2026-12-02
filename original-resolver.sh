#!/bin/bash
# Add only the native Gemini API hostname to the existing Antigravity DNS relay.
# Usage: bash gemini-bypass-macos.sh [apply|status|undo]
# No app binaries, certificates, account data, or other DNS rules are changed.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin

host=robinfrontend-pa.googleapis.com
resolver="/etc/resolver/$host"
service=com.antigravity.bypass.russia
command="${1:-apply}"
expected="# GEMINI-MACOS-BYPASS
# Added to an existing Antigravity DNS relay; remove with this script's undo command.
domain $host
nameserver 127.0.0.1
port 53
search_order 1
timeout 5"

fail() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }
owned() { [[ -f "$resolver" && ! -L "$resolver" ]] && [[ "$(cat "$resolver")" == "$expected" ]]; }
flush_dns() {
  /usr/bin/dscacheutil -flushcache
  /usr/bin/killall -HUP mDNSResponder
}
check_relay() {
  local info answers
  info="$(/bin/launchctl print "system/$service" 2>/dev/null)" || fail 'Служба Antigravity DNS не установлена. Сначала восстановите её штатным скриптом.'
  printf '%s\n' "$info" | /usr/bin/grep -Eq '^[[:space:]]*pid = [0-9]+' || fail 'Служба Antigravity DNS не запущена.'
  answers="$(/usr/bin/dig @127.0.0.1 "$host" A +short +time=3 +tries=1)" || fail 'Локальный DNS-релей не отвечает.'
  printf '%s\n' "$answers" | /usr/bin/awk '
    /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ {
      n = split($0, a, "."); valid = (n == 4)
      for (i = 1; i <= n; i++) if (a[i] > 255) valid = 0
      if (valid) found = 1
    }
    END { exit !found }
  ' || fail "Локальный DNS-релей не вернул IPv4-адрес для $host."
}

[[ "$(uname -s)" == Darwin ]] || fail 'Этот скрипт предназначен для macOS.'
[[ $# -le 1 ]] || fail 'Использование: bash gemini-bypass-macos.sh [apply|status|undo]'
case "$command" in apply|status|undo) ;; *) fail "Неизвестная команда: $command" ;; esac

if [[ "$command" == status ]]; then
  if owned; then
    printf 'Правило Gemini установлено: %s\n' "$resolver"
  elif [[ -e "$resolver" || -L "$resolver" ]]; then
    printf 'Есть постороннее или изменённое правило: %s\n' "$resolver"
    exit 1
  else
    printf 'Правило Gemini не установлено.\n'
  fi
  check_relay
  printf 'Служба Antigravity запущена; локальный DNS отвечает для %s.\n' "$host"
  exit 0
fi

if [[ $EUID -ne 0 ]]; then
  script="$(cd -- "$(dirname -- "$0")" && pwd)/$(basename -- "$0")"
  exec /usr/bin/sudo /bin/bash "$script" "$command"
fi

if [[ -e "$resolver" || -L "$resolver" ]]; then
  owned || fail "Файл $resolver посторонний или изменён. Он сохранён без изменений."
fi

if [[ "$command" == undo ]]; then
  if owned; then
    /bin/rm -- "$resolver"
    flush_dns
    printf 'Правило Gemini удалено. Остальные настройки сохранены.\n'
  else
    printf 'Правило Gemini уже отсутствует.\n'
  fi
  exit 0
fi

check_relay
if owned; then
  printf 'Правило Gemini уже установлено.\n'
else
  /bin/mkdir -p /etc/resolver
  # Refuse to overwrite a file created between the checks and this write.
  (umask 022; set -o noclobber; printf '%s\n' "$expected" > "$resolver") || fail "Не удалось безопасно создать $resolver."
  /bin/chmod 644 "$resolver"
fi
flush_dns
printf 'Правило Gemini установлено. Перезапустите Gemini и проверьте ответ модели.\n'
printf 'Откат: bash "%s" undo\n' "$0"
