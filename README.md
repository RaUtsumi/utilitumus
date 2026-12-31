# Utilitumus

[Русский](README.ru.md) · [Website (in Russian)](https://rautsumi.github.io/utilitumus/) · [Release notes](https://github.com/RaUtsumi/utilitumus/releases) · [Report a bug or suggest a utility](CONTRIBUTING.md)

**17 utilities for Apple silicon Macs running macOS 14.2 or later.** Turn down one app during a call, move a window to another display or find a screenshot you copied yesterday. Install just the tools you want. They keep working when you quit the launcher.

[**Download Utilitumus.zip**](https://github.com/RaUtsumi/utilitumus/releases/latest/download/Utilitumus.zip) · [Latest release](https://github.com/RaUtsumi/utilitumus/releases/latest) · [Install one utility without the launcher](docs/downloads.en.md)

<a name="установка"></a>

## Install Utilitumus

**Using the launcher**

1. Extract `Utilitumus.zip`, move `Utilitumus.app` to **Applications** and open it.
2. Open **Стор** (Store). Choose a utility to see its size and permissions, then click **＋**.
3. Select the utility in the sidebar to configure it. Grant permissions to the utility when you use a feature that needs them.

**If macOS blocks the first launch**, check that the archive came from the [official release](https://github.com/RaUtsumi/utilitumus/releases/latest). Utilitumus is self-signed. After trying to open it, check **System Settings → Privacy & Security**. Only choose **Open Anyway** if you trust the download.

**Without the launcher.** Use the [Terminal installer](docs/downloads.en.md#terminal) to install one utility as a per-user background service. Opening an extracted utility ZIP in Finder skips that setup and won’t start the service.

**Which version am I using?** The 0.9.13 launcher uses Russian labels. Look for the Russian names below in the Store. Language selection and direct launch from Finder are in the 0.10.0 source. The published utility ZIPs don’t yet support direct launch without an installed service.

## Choose a utility

### Windows and displays

| Utility | What you can do |
| --- | --- |
| **Windows** · Окна | Snap a window to a half or corner, or move it between displays. Use shortcuts, mouse buttons or screen edges. Requires Accessibility. |
| **Brightness** · Яркость | Dim an external display while keeping your laptop screen bright. Pause dimming from the menu bar. The overlay works in full screen and leaves the hardware backlight unchanged. |
| **Menu Bar** · Строка меню | Hide selected icons behind an arrow. Hold ⌘ and drag to reorder icons, or grant Accessibility to arrange them from a list on the primary display. |

### Sound and speech

| Utility | What you can do |
| --- | --- |
| **Mixer** · Микшер | Lower music during a call, mute a game or boost a quiet app up to 400%. Each app has its own 10-band EQ. Requires system audio recording permission. |
| **Sound** · Звук | Set the MacBook microphone as your preferred system input. Sound keeps it selected when you connect Bluetooth headphones. Apps can use their own input settings. Choose a preferred output or let macOS manage it. |
| **Voice** · Голос | Dictate into any text field using on-device recognition. Download a model first. Without Accessibility, paste the copied transcription with ⌘V. |
| **Read Aloud** · Озвучка | Select text and press ⌃⌥⇧S to listen at 0.5× to 3× speed. Press again to stop. Without Accessibility, use Services → Read Aloud. |

### Everyday tasks

| Utility | What you can do |
| --- | --- |
| **Clipboard** · Буфер | Find copied text, links and screenshots. Group reusable items into spaces and categories, then paste or drag them into another app. |
| **Browser** · Браузер | Set Utilitumus as your default browser. Route links by domain or source app, or pick a browser at the pointer. |
| **Keyboard** · Клавиатура | Switch languages with Fn and remember a different layout for each app. Fn detection requires Input Monitoring. |
| **Mouse** · Мышь | Reverse or smooth wheel scrolling without changing trackpad scrolling. Set a separate direction for Magic Mouse. Requires Accessibility. |
| **App Stash** · Стеш программ | Select apps and confirm that you want to quit them. Click **Вернуть** (Restore) to reopen them. Quitting a game does not trigger this step. With Accessibility, App Stash also tries to restore window positions. |

### Power and system activity

| Utility | What you can do |
| --- | --- |
| **Stay Awake** · Не спать | Prevent idle sleep during an export. Set a timer or turn it off manually. Choose whether the display stays on too. |
| **Battery** · Батарея | Track charge, capacity and cycle count, and set charge alerts. Enable discovery for trusted iPhones and iPads. Battery monitors charging but cannot limit it. |
| **Fans** · Вентиляторы | On supported Macs, choose system control, a fixed speed or a temperature sensor. Enable **Максимум в играх** to run fans at full speed when a recognized game comes to the foreground. Control requires an administrator-approved helper. |
| **System Load** · Нагрузка | Find out which apps, background agents and Claude Code sessions are using memory. Inspect the processes behind a session. |
| **Bots** · Боты | Find local Telegram bots and check their status and memory use. Start, stop or restart bots with a launchd label. Others are monitor-only. |

## What happens when a game starts?

Fans can switch to full speed automatically once you enable gaming mode. Quit the game to end that mode, or switch away for 60 seconds. App Stash works separately. You decide which apps to close and when to reopen them. Reopening an app does not guarantee that it will restore every document or window.

## Background activity and permissions

Both the Store and the Terminal installer put utilities in `/Applications/Utilitumus/`. Each runs in a separate process managed by macOS through a per-user LaunchAgent. You can quit the launcher and keep using the utilities. Hiding a utility removes it from the sidebar and keeps it running. Turn it off to stop its work, or remove it in the Store to uninstall it.

Each utility requests access for its own features. For example, Windows uses Accessibility to move windows, Mixer needs system audio recording to adjust app volume, and Fans needs administrator approval to install its control helper. The launcher checks the bundle identifier and signing certificate before installing a utility from the catalog.

The launcher checks for new versions at startup. You choose when to install a launcher update. Check the Store for utility updates. When the launcher is closed, eligible utilities can update themselves while idle. Update Fans and Clipboard manually.

## Build the launcher

From the repository root on a Mac with Xcode Command Line Tools installed, run

```bash
ADHOC_SIGN=1 NO_INSTALL=1 ./build.sh
```

This creates an ad hoc signed `build/Utilitumus.app` without installing it. The command also builds the bundled Links helper. See [Build from source](docs/build-from-source.md) to compile individual utilities. A local ad hoc signature differs from the one used for releases.

The launcher lives in [Sources/App](Sources/App). Each utility has an [app entry point](Sources/Apps) and [module implementation](Sources/Modules). The launcher communicates with utilities over XPC. [Sources/Kit](Sources/Kit) contains shared code.

## Feedback and license

[Bug reports and feature ideas](CONTRIBUTING.md) are welcome through GitHub Issues. The project does not accept external patches or pull requests.

Utilitumus is licensed under the [GNU GPL v3](LICENSE). Voice uses [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) (Apache 2.0). System Load is based on [lambscape](https://github.com/RaUtsumi/lambscape) (MIT).

[Third-party components and notices](docs/third-party.md)
