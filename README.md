# Utilitumus

[Русский](README.ru.md) · [Standalone utilities](docs/downloads.en.md) · [Report a bug or suggest an idea](CONTRIBUTING.md)

Utilitumus is a collection of small Mac apps. Pick a utility for one task, or use the launcher to install several, adjust their settings and manage updates from one window.

**Requirements** — Apple silicon and macOS 14.2 or later. The table includes Russian labels so you can find each utility in the launcher.

The interface starts in Russian. Choose **Настройки → Язык** to switch to English, Spanish or Simplified Chinese. Standalone windows have a language menu in the footer. The selection is shared across utilities. Some status messages and older release notes remain in Russian.

## Assistant · Development preview

**Available in a local development build.** The public download and the current `main` branch do not include Assistant yet. The utilities work independently without an AI subscription.

In the preview, press **⌘K** in the Center and type “Show me the Windows utility.” Press **Return** to send the command to Codex. Assistant shows the proposed action and target. Press **⌘Return** to apply it or **Esc** to cancel.

![Assistant proposes opening Windows and waits for confirmation](docs/images/assistant.png)

Assistant uses Codex CLI signed in with a ChatGPT account that has Codex access. It sends the command text to Codex, so leave out private information. The Center checks the proposed action against a fixed list before asking for confirmation.

- Open an installed utility, turn it on or off, or change its menu bar icon.
- Switch themes, adjust brightness across all displays, or open Settings or the Store.
- Open an HTTPS link included in your request using the Mac’s default handler.

### Where this is going

> I take calls on Bluetooth headphones. Keep the MacBook microphone active and turn down my music when I join.

The goal is to let you describe how you use your Mac. Assistant would recommend **Sound** for the microphone and **Mixer** for music volume, explain what each utility needs, and show the proposed changes together. You could skip any change, approve the rest and see which settings took effect.

The preview handles one action at a time. Recommending utilities, setting them up together and automating changes when a call starts are future work.

## Choose a utility

| What you want to do | Look for |
| --- | --- |
| Snap windows to a grid, dim individual displays or hide menu bar icons | Windows (Окна), Brightness (Яркость), Menu Bar (Строка меню) |
| Change mouse scrolling independently of the trackpad or remember a keyboard layout per app | Mouse (Мышь), Keyboard (Клавиатура) |
| Set the volume of one app or keep a preferred microphone and output | Mixer (Микшер), Sound (Звук) |
| Dictate text on your Mac, read a selection aloud or retrieve copied text | Voice (Голос), Read Aloud (Озвучка), Clipboard (Буфер) |
| Route links to different browsers or temporarily close a group of apps and restore it later | Browser (Браузер), App Stash (Стеш программ) |
| Keep your Mac awake, track battery health or adjust fan speeds | Stay Awake (Не спать), Battery (Батарея), Fans (Вентиляторы) |
| Inspect memory use and background processes or manage local Telegram bots | System Load (Нагрузка), Bots (Боты) |

## Get started

**One utility.** Check the [standalone download list](docs/downloads.en.md) for available builds and installation steps. A utility opened directly from Finder runs in its own window. Click its Dock icon to reopen the window or press ⌘Q to quit. Running it this way does not register a login agent or enable automatic updates.

**Several utilities.** If you have access to [GitHub Releases](https://github.com/RaUtsumi/utilitumus/releases), look for `Utilitumus.zip` in a launcher release. Extract it, move `Utilitumus.app` to Applications and open it. In the Store (**Стор**), select a utility to review its permissions, then click **＋** to install it. Access to the release files and catalog depends on repository visibility. Standalone links will appear after each build has been released and tested. Older archives may require the launcher.

The two modes share settings. Quit the standalone copy before installing the same utility through the launcher. If the launcher already manages that utility, opening it from Finder brings up the managed copy.

## Background activity and permissions

The launcher installs utilities in `/Applications/Utilitumus/`. Each runs in a separate process managed by macOS through a per-user LaunchAgent. You can quit the launcher and keep using the utilities. Hiding a utility removes it from the sidebar and keeps it running. Turn it off to stop its work, or remove it in the Store to uninstall it.

Each utility requests access for its own features. For example, Windows uses Accessibility to move windows, Mixer needs system audio recording to adjust app volume, and Fans needs administrator approval to install its control helper. The launcher checks the bundle identifier and signing certificate before installing a utility from the catalog.

## Build the launcher

From the repository root on a Mac with Xcode Command Line Tools installed, run

```bash
ADHOC_SIGN=1 NO_INSTALL=1 ./build.sh
```

This creates an ad hoc signed `build/Utilitumus.app` without installing it. The command also builds the bundled Links helper. See [Build from source](docs/build-from-source.md) to compile individual utilities. A local ad hoc signature differs from the one used for releases.

The launcher lives in [Sources/App](Sources/App). Each utility has an [app entry point](Sources/Apps) and [module implementation](Sources/Modules). The launcher communicates with utilities over XPC. [Sources/Kit](Sources/Kit) contains shared code.

## Feedback and license

[Bug reports and feature ideas](CONTRIBUTING.md) are welcome through GitHub Issues. The project does not accept external patches or pull requests.

Utilitumus is licensed under the [GNU GPL v3](LICENSE). Voice uses [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) (Apache 2.0). Load is based on [lambscape](https://github.com/RaUtsumi/lambscape) (MIT).

[Third-party components and notices](docs/third-party.md)
