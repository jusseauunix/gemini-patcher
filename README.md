# Gemini Patcher

Небольшое неофициальное приложение для macOS, которое восстанавливает DNS-маршрут настольного Gemini через уже установленный сервис [Antigravity Bypass Russia](https://github.com/vezlin1/antigravity-bypass-russia). Чёрная иконка помогает отличить утилиту от Gemini. Проект не связан с Google; Gemini и соответствующие товарные знаки принадлежат их владельцам. MIT-лицензия не предоставляет прав на чужие товарные знаки.

## Скачать

[Gemini-Patcher.dmg](https://github.com/jusseauunix/gemini-patcher/releases/latest/download/Gemini-Patcher.dmg) · [Релизы](https://github.com/jusseauunix/gemini-patcher/releases)

DMG содержит приложение и ссылку на «Программы». Предварительно собранное приложение имеет локальную ad-hoc подпись, без Developer ID и нотариализации Apple. Если macOS не разрешает запуск скачанного приложения, используйте локальную сборку из исходников, например через Homebrew. Отключать Gatekeeper не требуется.

## Homebrew

Установка из исходников через наш tap:

```sh
brew install jusseauunix/tap/gemini-patcher
gemini-patcher
```

Homebrew соберёт приложение локально и установит короткую команду. Компилятор Swift и SDK macOS должны быть доступны через Xcode или Command Line Tools. Установка пакета не меняет DNS; патч применяется отдельно кнопкой в приложении или командой `gemini-patcher apply`.

## Требования и установка

- Apple Silicon, macOS 15 или новее.
- Заранее установленный и настроенный DNS-сервис Antigravity Bypass Russia, слушающий `127.0.0.1:53`. Утилита не скачивает и не устанавливает этот сторонний сервис.
- Для сборки: Xcode Command Line Tools с поддержкой Swift 6 / SwiftUI. Python 3 нужен только для дополнительных офлайн-проверок.

Соберите приложение и перенесите его в «Программы»:

```sh
bash build.sh
ditto 'Gemini Patcher.app' '/Applications/Gemini Patcher.app'
```

Откройте Gemini Patcher из «Программ». Чтобы установить короткую команду для текущего пользователя:

```sh
mkdir -p "$HOME/.local/bin"
install -m 755 gemini-patcher "$HOME/.local/bin/gemini-patcher"
```

Каталог `~/.local/bin` должен присутствовать в `PATH` вашего терминала. Команда без аргументов открывает приложение:

```sh
gemini-patcher
gemini-patcher status
gemini-patcher status --json
gemini-patcher apply
gemini-patcher undo
```

Сборка подписывается локальной ad-hoc подписью. Это не Developer ID-подпись и не нотариализация Apple. `build.sh` не запрашивает права администратора и не меняет DNS.

## Что делает патч

Применение создаёт только `/etc/resolver/robinfrontend-pa.googleapis.com`, указывающий на существующий локальный DNS-релей, и обновляет системный DNS-кеш. Если установленный сервис остановлен, утилита пытается запустить его через его существующую конфигурацию launchd. Чужое или изменённое правило не перезаписывается; откат удаляет только собственное неизменённое правило.

Зелёный статус означает: правило совпадает с ожидаемым, сервис запущен, локальный DNS отвечает, а системный адрес совпадает с ответом релея. Это не проверка учётной записи, генерации изображений или доступности всех функций Google.

В приложении кнопка «Пропатчить» вызывает стандартный запрос авторизации macOS; терминальная команда использует `sudo`. Пароль вводится только в системном запросе или Терминале, не хранится утилитой и не передаётся её собственным серверам. Настройки учётной записи, исполняемые файлы Gemini и проверка TLS не изменяются. Используется уже настроенная инфраструктура маршрутизации стороннего обходчика, от которой зависит соединение.

После применения полностью закройте и снова откройте Gemini, чтобы старые соединения не сохраняли прежний маршрут. Статус можно обновить вручную; в открытом окне он также проверяется каждые 10 секунд.

## Проверки и исходники

```sh
/bin/bash -n gemini-patcher.sh
/bin/bash gemini-patcher.sh --self-check
/usr/bin/python3 test_backend.py
'Gemini Patcher.app/Contents/MacOS/GeminiPatcher' --self-check
```

Офлайн-проверки создают только временные файлы и не изменяют системный DNS. `original-resolver.sh` — исходная узкая версия правила для проверки совместимости; текущая реализация находится в `gemini-patcher.sh`. `App.swift` содержит нативный интерфейс, а `build-icon.swift` рисует иконку кодом без чтения ресурсов установленного Gemini.

Чтобы пересоздать ресурсы иконки:

```sh
/usr/bin/swift build-icon.swift .
/usr/bin/iconutil -c icns AppIcon.iconset -o AppIcon.icns
```

## English

Gemini Patcher is a small, unofficial macOS utility for the native Gemini application's DNS route. It depends on an existing [Antigravity Bypass Russia](https://github.com/vezlin1/antigravity-bypass-russia) DNS relay at `127.0.0.1:53`; it does not install that service. It is not affiliated with Google. The black icon distinguishes this utility from Gemini, and the MIT license does not grant rights to third-party trademarks.

Requires Apple Silicon and macOS 15+. Install from source with `brew install jusseauunix/tap/gemini-patcher`, or build with `bash build.sh` using Xcode Command Line Tools, then copy `Gemini Patcher.app` to `/Applications`. Optionally install the included `gemini-patcher` launcher in a directory on your `PATH`. Available commands: `status`, `status --json`, `apply`, and `undo`; no arguments opens the app.

Applying the patch creates only the native API host's resolver rule, refreshes the DNS cache, and can restart the already-installed relay if needed. Unknown or modified resolver files are preserved. Green indicates that the local DNS configuration and relay checks pass, not that every Google API or account feature is available. The app uses standard macOS administrator authorization; the CLI uses `sudo`. Credentials are not stored. Gemini binaries, account settings, and TLS validation are not modified. Restart Gemini after applying the rule.

The build is locally ad-hoc signed, not Developer ID signed or notarized. The offline checks listed above require no administrator privileges and do not change system networking.
