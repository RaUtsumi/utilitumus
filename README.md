<p align="center"><img src="docs/images/appicon.png" width="88" alt=""></p>
<h1 align="center">Utilitumus</h1>
<p align="center"><strong>14 native Mac utilities built with Swift. Install only the ones you need.</strong></p>
<p align="center"><a href="https://github.com/RaUtsumi/utilitumus/releases/download/v0.9.13/Utilitumus.zip"><img src="docs/images/install-en.svg" width="225" height="46" alt="Download for Mac"></a></p>
<p align="center">Apple silicon · macOS 14.2+ · ZIP</p>

<p align="center">
  <a href="https://rautsumi.github.io/utilitumus/en/home.html">Website</a> ·
  <a href="docs/images/Utilitumus-GitHub-60.mp4?raw=true">Watch demo</a> ·
  <a href="https://rautsumi.github.io/utilitumus/en/">Guides</a> ·
  <a href="README.ru.md">Russian</a>
</p>

[![A selection of utilities in the Store](docs/images/utilities.png)](https://rautsumi.github.io/utilitumus/en/home.html#stories)

Use the Center to install utilities, change settings and check for updates. Your utilities keep running when you quit the Center.

## Find a utility

<img src="docs/images/windows.png" width="22" alt=""> **Workspace** · [Windows](https://rautsumi.github.io/utilitumus/en/windows/) · [Menu Bar](https://rautsumi.github.io/utilitumus/en/menubar/) · [Browser](https://rautsumi.github.io/utilitumus/en/browser/)

<img src="docs/images/sound.png" width="22" alt=""> **Audio &amp; Display** · [Mixer](https://rautsumi.github.io/utilitumus/en/mixer/) · [Sound](https://rautsumi.github.io/utilitumus/en/sound/) · [Brightness](https://rautsumi.github.io/utilitumus/en/brightness/)

<img src="docs/images/keyboard.png" width="22" alt=""> **Input &amp; Text** · [Clipboard](https://rautsumi.github.io/utilitumus/en/clipboard/) · [Voice](https://rautsumi.github.io/utilitumus/en/voice/) · [Read Aloud](https://rautsumi.github.io/utilitumus/en/speak/) · [Keyboard](https://rautsumi.github.io/utilitumus/en/keyboard/)

<img src="docs/images/power.png" width="22" alt=""> **System &amp; Power** · [System Load](https://rautsumi.github.io/utilitumus/en/load/) · [Battery](https://rautsumi.github.io/utilitumus/en/power/) · [Fans](https://rautsumi.github.io/utilitumus/en/fans/) · [Stay Awake](https://rautsumi.github.io/utilitumus/en/awake/)

The demo shows how to install Fans, pin it to the menu bar and check fan speeds. The second half previews Assistant in a development build.

## Get started

**One utility.** Check the [standalone download list](docs/downloads.en.md) for available builds and installation steps. A utility opened directly from Finder runs in its own window. Click its Dock icon to reopen the window or press ⌘Q to quit. Running it this way does not register a login agent or enable automatic updates.

**Through the Center.** [Download the ZIP](https://github.com/RaUtsumi/utilitumus/releases/download/v0.9.13/Utilitumus.zip), extract it and move Utilitumus to Applications. Open the Store, choose a utility and review its permissions before installing it. To change the interface language, go to **Settings → Language**.

The two modes share settings. Quit the standalone copy before installing the same utility through the launcher. If the launcher already manages that utility, opening it from Finder brings up the managed copy.

## Assistant · Development preview

**Available in a local development build.** The public download and the current `main` branch do not include Assistant yet. The utilities work independently without an AI subscription.

In the preview, press **⌘K** in the Center and type “Show me the Windows utility.” Press **Return** to send the command to Codex. Assistant shows the proposed action and target. Press **⌘Return** to apply it or **Esc** to cancel.

![Assistant proposes opening Windows and waits for confirmation](docs/images/confirm.png)

Assistant uses Codex CLI signed in with a ChatGPT account that has Codex access. It sends the command text to Codex, so leave out private information. The Center checks the proposed action against a fixed list before asking for confirmation.

- Open an installed utility, turn it on or off, or change its menu bar icon.
- Switch themes, adjust brightness across all displays, or open Settings or the Store.
- Open an HTTPS link included in your request using the Mac’s default handler.

### Where this is going

> I take calls on Bluetooth headphones. Keep the MacBook microphone active and turn down my music when I join.

The goal is to let you describe how you use your Mac. Assistant would recommend **Sound** for the microphone and **Mixer** for music volume, explain what each utility needs, and show the proposed changes together. You could skip any change, approve the rest and see which settings took effect.

The preview handles one action at a time. Recommending utilities, setting them up together and automating changes when a call starts are future work.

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
