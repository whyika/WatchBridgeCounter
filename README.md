# WatchBridgeCounter — iOS + watchOS без Mac, на Windows, бесплатно

Тестовый проект и полный конвейер разработки нативных приложений **iPhone + Apple Watch**
на **Windows**, без Mac и без платного Apple Developer Program:

```
VS Code (Windows) ──git push──▶ GitHub Actions (macOS 26, Xcode 26) ──▶ unsigned IPA
                                     │ XcodeGen → xcodebuild → тесты → проверка совместимости
                                     ▼
Get-LatestBuild.ps1 (автоскачивание, SHA-256, отчёт) ──▶ WatchBridge ──▶ iPhone + Apple Watch
                                                    └──▶ Sideloadly ──▶ iPhone (быстрая проверка)
```

## Что внутри

| Часть | Файлы | Что делает |
|---|---|---|
| Приложение iPhone (SwiftUI) | `iOSApp/` | Счётчик, кнопки −1 / +1 / +10 / Сброс, история, статус синхронизации, экран логов |
| Приложение Apple Watch (SwiftUI) | `WatchApp/` | Тот же счётчик, кнопки, статус связи, логи с отправкой на iPhone |
| Общий код | `Shared/` | `CounterStore` (локальное сохранение в UserDefaults), `ConnectivityManager` (WatchConnectivity), `AppLog` (журнал ошибок в файл) |
| Тесты | `Tests/` | 11 юнит-тестов логики слияния и сохранения, запускаются в облаке на iOS Simulator |
| Проект | `project.yml` | Спецификация XcodeGen: `.xcodeproj` не хранится в git, генерируется в облаке |
| Облачная сборка | `.github/workflows/build-ipa.yml`, `scripts/ci/` | Сборка unsigned IPA с `Watch/CounterWatch.app` внутри, логи, проверка совместимости с бесплатным Apple ID |
| Windows | `scripts/windows/`, `.vscode/` | Установка окружения, установка WatchBridge, автоскачивание сборок, задачи VS Code |

**Синхронизация.** Каждое изменение отправляется через `updateApplicationContext` (система
гарантированно доставит последнее состояние, даже если второе устройство сейчас недоступно)
и, если собеседник на связи, ещё и через `sendMessage` (мгновенно). Конфликты решаются по правилу
«последняя запись побеждает». App Groups, iCloud и push не используются, поэтому всё работает
с бесплатным Apple ID.

**Логирование ошибок.**
* В облаке: полные логи `xcodebuild`, `errors.txt` с выжимкой ошибок, `.xcresult`, аннотации и
  сводка прямо на странице запуска; артефакт `build-logs` сохраняется даже при падении.
* На Windows: `logs\*.log` всех скриптов; при упавшей сборке `Get-LatestBuild.ps1` сам скачивает логи
  и печатает первые ошибки.
* На устройствах: `Documents/app.log` (iPhone), `watch.log` (пересылается с часов), отчёты о сбоях
  MetricKit в `Documents/Diagnostics/`. Всё видно в приложении (экран «Логи») и в Apple Devices/iTunes → «Файлы».

**Проверка совместимости с бесплатным Apple ID** (`scripts/ci/check_ipa.py`, запускается после каждой сборки):
структура IPA для WatchBridge, `WKCompanionAppBundleIdentifier`, bundle ID часов, архитектуры
(не сборка ли для симулятора), запрещённые для Personal Team entitlements (Push, iCloud, Apple Pay…),
рискованные (App Groups), лимиты «3 активных приложения / 10 App ID в неделю», шаблонный bundle ID.

## Быстрый старт

1. Установите программы → [docs/SETUP.md, шаги 1–4](docs/SETUP.md).
2. Опубликуйте репозиторий на GitHub (публичный — сборки бесплатны) → [шаг 5](docs/SETUP.md#шаг-5-репозиторий-на-github-и-первая-облачная-сборка).
3. Скачайте IPA: `.\scripts\windows\Get-LatestBuild.ps1 -Wait -Open`.
4. Установите на iPhone и часы через WatchBridge → [шаг 7](docs/SETUP.md#шаг-7-установка-на-iphone-и-apple-watch-через-watchbridge).
5. Пройдите [чек-лист тестирования на устройствах](docs/TESTING.md).

Проблемы → [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Стоимость: 0 ₽

| Сервис | Почему бесплатно |
|---|---|
| GitHub + GitHub Actions | Стандартные GitHub-hosted раннеры (включая `macos-26`) бесплатны для **публичных** репозиториев. В приватном macOS-минуты расходуют включённую квоту плана. |
| Apple ID | Бесплатный аккаунт (Personal Team): подпись на 7 дней, без App Store |
| XcodeGen, WatchBridge, xcbeautify | Open source (MIT) |
| Sideloadly | Бесплатная программа |
| Git, GitHub CLI, VS Code, iTunes/iCloud | Бесплатные |

## Ограничения бесплатного Apple ID (учтены в проекте)

* Подпись действует **7 дней** — потом нужно переподписать (WatchBridge умеет автопродление, Sideloadly тоже).
* Не больше **3 активных** приложений, подписанных бесплатным аккаунтом; вложенные бандлы тоже
  считаются. Этот IPA занимает **2 слота** (iPhone + часы).
* Не больше **10 App ID за 7 дней**. Не меняйте bundle ID без нужды: каждый новый тратит лимит.
* Нет push-уведомлений, iCloud, Apple Pay, Associated Domains и т. п. — проверка в CI это отлавливает.

## Проверенные версии (14.12.2026)

| Инструмент | Версия | Источник |
|---|---|---|
| GitHub runner `macos-26` | образ 20261207, Xcode 26.6 по умолчанию, watchOS SDK 26.5 | [runner-images](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md) |
| XcodeGen | 2.49.1 | [releases](https://github.com/yonaskolb/XcodeGen/releases) |
| WatchBridge | 0.1.8 (проверен на железе 12.11.2026) | [AdminZachary/WatchBridge](https://github.com/AdminZachary/WatchBridge) |
| actions/checkout, actions/upload-artifact | v7 | GitHub Marketplace |
| xcbeautify | 3.2.1 (предустановлен на раннере) | runner-images |

Сайт sideloadly.io из этой среды открыть не удалось — сверяйтесь с ним напрямую (версия,
требования к iTunes/iCloud). Поведение Sideloadly с Watch-приложениями описано по README проекта
[HermesEnabler](https://github.com/pookjw/HermesEnabler).

Swift 5 language mode, iOS 17+ / watchOS 10+ (Apple Watch SE 3 работает на watchOS 26+).
