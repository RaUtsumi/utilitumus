# Utilitumus

Maintainer · [RaUtsumi](https://github.com/RaUtsumi) · [X @Ra_Utsumi](https://x.com/Ra_Utsumi) · [Threads @ra_utsumi](https://www.threads.com/@ra_utsumi)

[Russian](README.ru.md) · [Website (in Russian)](https://rautsumi.github.io/utilitumus/) · [Release notes](https://github.com/RaUtsumi/utilitumus/releases) · [Report a bug or suggest a utility](CONTRIBUTING.md)

[Changelog](CHANGELOG.md) · [Upcoming changes](.changeset/README.md)

**Utilitumus brings together 14 native Mac utilities written in Swift.** Install just the tools you need. If all you want is per-app volume control, Mixer is enough. Each utility runs independently, even when you quit the launcher.

Requires an Apple silicon Mac running macOS 14.2 or later.

[**Download Utilitumus.zip**](https://github.com/RaUtsumi/utilitumus/releases/latest/download/Utilitumus.zip) · [Latest release](https://github.com/RaUtsumi/utilitumus/releases/latest) · [Install one utility without the launcher](docs/downloads.en.md)

## Install Utilitumus

**Using the launcher**

1. Extract `Utilitumus.zip`, move `Utilitumus.app` to **Applications** and open it.
2. Open the **Store**. Choose a utility to see its size and permissions, then click **＋**.
3. Select the utility in the sidebar to configure it. Grant permissions to the utility when you use a feature that needs them.

**If macOS blocks the first launch**, check that the archive came from the [official release](https://github.com/RaUtsumi/utilitumus/releases/latest). Utilitumus is self-signed. After trying to open it, check **System Settings → Privacy & Security**. Only choose **Open Anyway** if you trust the download.

**Without the launcher.** Use the [Terminal installer](docs/downloads.en.md#terminal) to install one utility as a per-user background service. Opening an extracted utility ZIP in Finder skips that setup and won’t start the service.

**Which version am I using?** The 0.9.13 launcher uses Russian labels. For the labels shown in this release, see the [Russian guide](README.ru.md). The 0.10.0 source supports direct launch from Finder. Choose Russian, English, or Spanish in launcher settings or at the bottom of a standalone utility window. The setting applies to all utilities. The published utility ZIPs don’t yet support direct launch without an installed service.

## Where Utilitumus is headed

I build each utility around a specific need. For example, Sound restores your preferred microphone if macOS switches inputs when you connect headphones. I use Swift and native macOS APIs to keep everyday actions responsive.

I plan to add optional AI modules to individual utilities so you can use a subscription you already have. For example, after dictating a note in Voice, you could ask Codex to turn it into a task list and review the result before pasting. Codex integration is not available yet. Supported services and subscription plans have yet to be determined.

## Choose a utility

### Windows and displays

| Utility | What you can do |
| --- | --- |
| **Windows** | Snap a window to a half or corner, or move it between displays. Use shortcuts, mouse buttons or screen edges. Requires Accessibility. |
| **Brightness** | Dim an external display while keeping your laptop screen bright. Pause dimming from the menu bar. Version 1.0.0 leaves the backlight unchanged. Dimming may briefly disappear when entering full screen. |
| **Menu Bar** | Hide selected icons behind an arrow. Hold ⌘ and drag to reorder icons, or grant Accessibility to arrange them from a list on the primary display. |

### Sound and speech

| Utility | What you can do |
| --- | --- |
| **Mixer** | Lower music during a call, mute a game or boost a quiet app up to 400%. Each app has its own 10-band EQ. Requires system audio recording permission. |
| **Sound** | Set the MacBook microphone as your preferred system input. Sound keeps it selected when you connect Bluetooth headphones. Apps can use their own input settings. Choose a preferred output or let macOS manage it. |
| **Voice** | Dictate into any text field using on-device recognition. Download a model first. Without Accessibility, paste the copied transcription with ⌘V. |
| **Read Aloud** | Select text and press ⌃⌥⇧S to listen at 0.5× to 3× speed. Press again to stop. Without Accessibility, use Services → Read Aloud. |

### Everyday tasks

| Utility | What you can do |
| --- | --- |
| **Clipboard** | Find copied text, links and screenshots. Group reusable items into spaces and categories, then paste or drag them into another app. |
| **Browser** | Set Utilitumus as your default browser. Route links by domain or source app, or pick a browser at the pointer. |
| **Keyboard** | Switch languages with Fn and remember a different layout for each app. Fn detection requires Input Monitoring. |

### Power and system activity

| Utility | What you can do |
| --- | --- |
| **Stay Awake** | Prevent idle sleep during an export. Set a timer or turn it off manually. Choose whether the display stays on too. |
| **Battery** | Track charge, capacity and cycle count, and set charge alerts. Enable discovery for trusted iPhones and iPads. Battery monitors charging but cannot limit it. |
| **Fans** | On supported Macs, choose system control, a fixed speed or a temperature sensor. Enable **Full speed while gaming** to run fans at full speed when a recognized game comes to the foreground. Control requires an administrator-approved helper. |
| **System Load** | Find out which apps, background agents and Claude Code sessions are using memory. Inspect the processes behind a session. |

## What happens when a game starts?

Fans can switch to full speed automatically once you enable gaming mode. Quit the game to end that mode, or switch away for 60 seconds.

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
