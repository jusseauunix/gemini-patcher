# Gemini Patcher 1.1.0

Неофициальная утилита для восстановления соединения настольных Gemini и Antigravity на macOS. Версия 1.1.0 настраивает пять API-доменов через проверенный адрес обхода в `/etc/hosts`. Заранее устанавливать Antigravity Bypass Russia или локальный DNS-релей не требуется; утилита подходит для нового Mac.

Проект не связан с Google. Gemini и Antigravity — товарные знаки их владельцев; MIT-лицензия не предоставляет прав на чужие товарные знаки.

## Установка через Homebrew

Требуются Apple Silicon и macOS 15 Sequoia или новее. Для локальной сборки нужны Xcode Command Line Tools с компилятором Swift и SDK macOS. Если они ещё не установлены:

```sh
xcode-select --install
```

Затем установите утилиту:

```sh
brew install jusseauunix/tap/gemini-patcher
gemini-patcher
```

Homebrew соберёт приложение из исходников и установит Python 3.14 как зависимость. Установка и сборка не применяют патч и не меняют сетевые настройки системы. Для обновления установленной версии:

```sh
brew update
brew upgrade jusseauunix/tap/gemini-patcher
```

После установки откройте приложение командой `gemini-patcher` и нажмите «Пропатчить». macOS запросит права администратора в стандартном системном окне. Полностью закройте и снова откройте Gemini и Antigravity после применения.

## Команды

```sh
gemini-patcher                  # открыть приложение
gemini-patcher status           # проверить состояние
gemini-patcher status --json    # получить состояние в JSON
gemini-patcher apply            # применить маршруты
gemini-patcher undo             # восстановить сохранённые настройки
```

CLI-команды `apply` и `undo` используют `sudo` в Терминале. При работе через приложение пароль вводится в системном окне macOS. Утилита не хранит пароль. Проверка состояния не требует прав администратора.

## Что меняется

Патч закрепляет `robinfrontend-pa.googleapis.com`, `daily-cloudcode-pa.googleapis.com`, `cloudcode-pa.googleapis.com`, `generativelanguage.googleapis.com` и `aicode.googleapis.com` за адресом `31.58.216.201`. Он сохраняет исходные настройки для отката, обновляет только относящиеся к этим доменам управляемые записи и сбрасывает DNS-кеш. Совместимое прежнее правило Gemini, направляющее запросы на локальный DNS-релей, удаляется при переходе на новый маршрут. При конфликте с неизвестными или изменёнными записями операция останавливается.

`undo` восстанавливает сохранённые настройки, если управляемые записи не были изменены извне. Посторонние записи сохраняются. Исполняемые файлы приложений, аккаунты и проверка TLS не изменяются.

Это обход для перечисленных API, а не VPN для всего компьютера. Патч не зависит от запущенного VPN или локального DNS-релея; доступность адреса обхода зависит от сети и может со временем измениться. Вложения и другие функции могут использовать отдельные серверы Google, которые этот маршрут не охватывает.

## Проверка после применения

Статус приложения подтверждает локальные настройки маршрута. Доступность сервера и ответ модели проверяются отдельно: зелёный статус не подтверждает доступ аккаунта, квоты и работу всех функций Google.

После перезапуска отправьте короткий запрос в Gemini и Antigravity и дождитесь ответа модели. Если нужны вложения или изображения, проверьте их отдельно. Сохраните результат `gemini-patcher status --json`, если проблема повторяется. Не запускайте другие патчи вслепую: сначала выясните, какие правила они заменяют.

## Сборка из исходников

Homebrew — основной способ установки. Для ручной сборки установите Python 3.14 и Command Line Tools, затем выполните в каталоге проекта:

```sh
brew install python@3.14
bash build.sh
ditto 'Gemini Patcher.app' '/Applications/Gemini Patcher.app'
```

Результат подписывается локальной ad-hoc подписью; Developer ID и нотариализации Apple нет. Отключать Gatekeeper не требуется. Готовые образы и исходники находятся в [релизах](https://github.com/jusseauunix/gemini-patcher/releases).

Для ручной установки короткой команды после копирования приложения в `/Applications`:

```sh
mkdir -p "$HOME/.local/bin"
install -m 755 gemini-patcher "$HOME/.local/bin/gemini-patcher"
```

Добавьте `~/.local/bin` в `PATH`, если этот каталог ещё не используется вашим Терминалом.

## Проверки разработчика

```sh
/bin/bash -n gemini-patcher.sh
/bin/bash -n recover-google-ai-macos.sh
/bin/bash gemini-patcher.sh --self-check
/opt/homebrew/opt/python@3.14/bin/python3.14 test_backend.py
/opt/homebrew/opt/python@3.14/bin/python3.14 test_recovery.py
bash build.sh
'Gemini Patcher.app/Contents/MacOS/GeminiPatcher' --self-check
/usr/bin/codesign --verify --deep --strict 'Gemini Patcher.app'
```

Офлайн-проверки работают во временных файлах и не меняют сетевые настройки. Они не заменяют проверку реального ответа модели. `App.swift` содержит нативный интерфейс; `gemini-patcher.sh` — команды и состояние; `recover-google-ai-macos.sh` — применение маршрутов и откат. Иконка создаётся из собственного `build-icon.swift`.

## English

Gemini Patcher 1.1.0 is an unofficial macOS utility for the native Gemini and Antigravity API routes. It supports a fresh Mac: no Antigravity Bypass Russia installation or local DNS relay is required. Requirements: Apple Silicon, macOS 15+, and Xcode Command Line Tools for the local Swift build. Install with `brew install jusseauunix/tap/gemini-patcher`; Homebrew also installs Python 3.14.

Installation does not apply the patch. Open `gemini-patcher` and use the apply button, or run `gemini-patcher apply`. The app uses standard macOS administrator authorization; CLI apply/undo use `sudo`. The patch saves the original settings and pins five API hostnames in `/etc/hosts`; `undo` restores the saved settings while refusing unexpected changes. It does not modify app binaries, account settings, or TLS validation.

Restart Gemini and Antigravity after applying, then verify an actual model reply. Local status and TLS connectivity do not prove account eligibility or every feature. The fixed bypass endpoint can become unavailable, and separate Google upload/media hosts are outside this patch's scope. Builds are ad-hoc signed, not Developer ID signed or notarized. The project is not affiliated with Google.
