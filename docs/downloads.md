# Установка утилиты на Mac

[English](downloads.en.md) · [О проекте](../README.ru.md) · [Сообщить об ошибке](../CONTRIBUTING.ru.md)

Нужен Mac с Apple Silicon и macOS 14.2 или новее. Все три способа установки используют один [каталог](../Catalog/catalog.json).

Чтобы воспользоваться одной утилитой без Центра, скачай ZIP из таблицы ниже или установи её через [Терминал](#терминал). Остальные утилиты скачивать не придётся. Для работы не нужна подписка на ИИ. [Как развивается Utilitumus](../README.ru.md#от-проблемы-до-настроенного-mac)

## Стор

[Скачай Utilitumus.zip](https://github.com/RaUtsumi/utilitumus/releases/latest/download/Utilitumus.zip), [установи центр](../README.ru.md#установка) и нажми «＋» рядом с утилитой в «Сторе». После выхода из центра утилиты продолжат работать.

## Терминал

Одну утилиту можно установить без центра. В корне локальной копии репозитория выполни первую команду, чтобы проверить архив «Не спать» и увидеть пути установки. Вторую выполняй только для установки.

```bash
bash install.sh awake --dry-run
bash install.sh awake
```

Вместо `awake` подставь идентификатор из каталога, например `fans` или `brightness`. Укажи его в обеих командах. Без идентификатора [установщик](../install.sh) ставит центр.

Установщик проверит архив и подпись, поместит `Awake.app` в `/Applications/Utilitumus/` и зарегистрирует службу пользователя (LaunchAgent). Открой установленное приложение в Finder, чтобы служба показала окно. Разрешения каждая утилита запросит отдельно.

## Прямой запуск из ZIP

Скачай одну утилиту и открой её из Finder. Для такого запуска не нужны Центр и фоновая служба. Обновления устанавливаются вручную.

| Утилита | Приложение | Скачать без центра |
| --- | --- | --- |
| Батарея | `Power.app` | [ZIP · 1.0.1](https://github.com/RaUtsumi/utilitumus/releases/download/power-v1.0.1/Power.zip) |
| Браузер | `Browser.app` | [ZIP · 1.3.2](https://github.com/RaUtsumi/utilitumus/releases/download/browser-v1.3.2/Browser.zip) |
| Буфер | `Clipboard.app` | [ZIP · 1.4.7](https://github.com/RaUtsumi/utilitumus/releases/download/clipboard-v1.4.7/Clipboard.zip) |
| Вентиляторы | `Fans.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/fans-v1.3.1/Fans.zip) |
| Голос | `Voice.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/voice-v1.3.1/Voice.zip) |
| Звук | `Sound.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/sound-v1.3.1/Sound.zip) |
| Клавиатура | `Keyboard.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/keyboard-v1.3.1/Keyboard.zip) |
| Микшер | `Mixer.app` | [ZIP · 1.4.4](https://github.com/RaUtsumi/utilitumus/releases/download/mixer-v1.4.4/Mixer.zip) |
| Нагрузка | `Load.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/load-v1.3.1/Load.zip) |
| Не спать | `Awake.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/awake-v1.3.1/Awake.zip) |
| Озвучка | `Speak.app` | [ZIP · 1.3.0](https://github.com/RaUtsumi/utilitumus/releases/download/speak-v1.3.0/Speak.zip) |
| Окна | `Windows.app` | [ZIP · 1.0.5](https://github.com/RaUtsumi/utilitumus/releases/download/windows-v1.0.5/Windows.zip) |
| Строка меню | `Menubar.app` | [ZIP · 1.0.1](https://github.com/RaUtsumi/utilitumus/releases/download/menubar-v1.0.1/Menubar.zip) |
| Яркость | `Brightness.app` | [ZIP · 1.0.1](https://github.com/RaUtsumi/utilitumus/releases/download/brightness-v1.0.1/Brightness.zip) |

<details>
<summary>Как проверить подпись и перейти в Центр</summary>

## Как перейти в Центр

Если центр не установлен, внизу окна есть ссылка «Скачать Utilitumus». Можно продолжать пользоваться утилитой отдельно. Чтобы получать обновления через Центр, заверши отдельную копию через ⌘Q, открой Utilitumus и установи ту же утилиту из Стора. У копий общие настройки. macOS может повторно запросить разрешения. Перед удалением отдельной копии проверь работу утилиты из Центра.

## Как установить

1. Скачай ZIP из таблицы. Сверь его SHA-256 с полем `sha256` нужной записи в [каталоге](../Catalog/catalog.json). Например, для «Не спать» выполни `shasum -a 256 ~/Downloads/Awake.zip`.
2. Распакуй ZIP. Проверь подпись до первого запуска. В примере ниже замени `awake` на имя приложения строчными буквами и `Awake.app` на имя из таблицы.
3. Перетащи приложение в «Программы» (`/Applications` или `~/Applications`) и открой его. Папка `/Applications/Utilitumus` отведена для копий, установленных через «Стор» или Терминал. Если утилита уже работает через центр, не запускай вторую копию.

```bash
codesign --verify --deep --strict \
  -R='identifier "local.utilitumus.app.awake" and certificate leaf = H"31e93f4b9e4ada7f6de82066c2194b35d92f7db4"' \
  ~/Downloads/Awake.app
```

При ошибке проверки не открывай приложение. Сертификат Utilitumus самоподписанный, поэтому macOS может запросить подтверждение в «Системные настройки → Конфиденциальность и безопасность».

</details>

## Подготовка таблицы для выпуска

В корне репозитория запусти `scripts/prepare-downloads.py package build/apps/Awake.app` для новой подписанной сборки. Скрипт создаст рядом `Awake.zip` и выведет SHA-256. Существующий файл он не заменит. Пробная упаковка не меняет каталог и не публикует релиз.

После выпуска проверь доступность загрузок на GitHub. Сохрани полученные из релизов ZIP в отдельной папке и передай все проверенные архивы одной командой, например `scripts/prepare-downloads.py table build/downloads/*.zip`. Замени таблицу выше выводом команды. Для английской таблицы добавь `--language en` после `table`. Без архивов команда покажет список без ссылок.

Скрипт работает локально. Для каждого архива он сверяет адрес релиза и SHA-256 с каталогом, вызывает `install.sh <id> --check-standalone` с локальным источником и проверяет подпись приложения и помощников, версию и подписанную метку самостоятельного запуска. При ошибке он не выводит таблицу. Личные утилиты в список не входят.
