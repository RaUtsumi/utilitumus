<p align="center"><img src="docs/images/appicon.png" width="72" alt=""></p>
<h1 align="center">Utilitumus</h1>
<p align="center"><strong>A hub for 14 native Mac utilities built with Swift.</strong><br>Install just the tools you need. Each runs on its own, even after you quit the Center.</p>
<p align="center"><a href="https://github.com/RaUtsumi/utilitumus/releases/download/v0.9.13/Utilitumus.zip"><img src="docs/images/install-en.svg" width="225" height="46" alt="Download for Mac"></a></p>
<p align="center">Apple silicon · macOS 14.2+ · ZIP</p>

<p align="center">
  <a href="https://rautsumi.github.io/utilitumus/en/home.html">Website</a> ·
  <a href="docs/images/Utilitumus-GitHub-60.mp4?raw=true">Watch demo</a> ·
  <a href="https://rautsumi.github.io/utilitumus/en/">Guides</a> ·
  <a href="README.ru.md">Russian</a>
</p>

![Utilitumus Center with Windows and Mixer in the sidebar and the Store open to all four utility groups](docs/images/center.png)

<p align="center"><sub>The Store in a development build. <a href="#assistant">Assistant</a> is still in preview.</sub></p>

## Find a utility

<img src="docs/images/windows.png" width="22" alt=""> **Workspace** · [Windows](https://rautsumi.github.io/utilitumus/en/windows/) · [Menu Bar](https://rautsumi.github.io/utilitumus/en/menubar/) · [Browser](https://rautsumi.github.io/utilitumus/en/browser/)<br>
Snap windows across displays, hide menu bar icons or send work links to a different browser.

<img src="docs/images/sound.png" width="22" alt=""> **Audio &amp; Display** · [Mixer](https://rautsumi.github.io/utilitumus/en/mixer/) · [Sound](https://rautsumi.github.io/utilitumus/en/sound/) · [Brightness](https://rautsumi.github.io/utilitumus/en/brightness/)<br>
Turn down a single app, keep your preferred microphone or dim a second display.

<img src="docs/images/keyboard.png" width="22" alt=""> **Input &amp; Text** · [Clipboard](https://rautsumi.github.io/utilitumus/en/clipboard/) · [Voice](https://rautsumi.github.io/utilitumus/en/voice/) · [Read Aloud](https://rautsumi.github.io/utilitumus/en/speak/) · [Keyboard](https://rautsumi.github.io/utilitumus/en/keyboard/)<br>
Find something you copied, dictate into a text field, listen to a selection or switch keyboard layouts by app.

<img src="docs/images/power.png" width="22" alt=""> **System &amp; Power** · [System Load](https://rautsumi.github.io/utilitumus/en/load/) · [Battery](https://rautsumi.github.io/utilitumus/en/power/) · [Fans](https://rautsumi.github.io/utilitumus/en/fans/) · [Stay Awake](https://rautsumi.github.io/utilitumus/en/awake/)<br>
Check memory use, battery health and fan speeds, or keep your Mac awake during an export.

## Get started

1. [Download Utilitumus for Mac](https://github.com/RaUtsumi/utilitumus/releases/download/v0.9.13/Utilitumus.zip), unzip it and move the app to **Applications**. You can change the interface language in **Settings → Language**.
2. Open **Store** in the Center. Choose a utility, review its permissions and install it.
3. Drag a utility to the top of the sidebar to pin its icon to the menu bar. You can now quit the Center.

[Watch the demo](docs/images/Utilitumus-GitHub-60.mp4?raw=true) to see how to install Fans, pin it to the menu bar and open Windows with Assistant.

**Running a utility on its own.** Each utility is a separate Mac app. Standalone downloads are [pending release](docs/downloads.en.md). If you build one from source, you can open it in Finder without setting up automatic launch or updates. Click its Dock icon to reopen the window or press **⌘Q** to quit. Both modes share settings. Quit the standalone copy before installing the same utility through the Center. If the Center already manages it, Finder opens the managed copy.

## Assistant

**Development preview.** Assistant is built into a local test version of the Center. The 0.9.13 download does not include it. See the [Assistant guide](docs/assistant.md) for setup and supported commands. All 14 utilities work without an AI subscription.

In the preview, press **⌘K**, type “Show me the Windows utility” and press **Return**. The Center checks the proposed action against its list of supported commands. Review the target, then press **⌘Return** to apply the change on your Mac or **Esc** to cancel.

![Assistant proposes opening Windows and waits for confirmation](docs/images/confirm.png)

Assistant can handle **one action per request**. For example, it can pin Fans to the menu bar, enable Windows, switch themes, set brightness across all displays or open an HTTPS link you provide.

The preview uses the local Codex CLI, signed in with a ChatGPT account that has Codex access. The Center sends your request and the list of supported commands to Codex. Requests count toward your account’s Codex limits. Leave out private details and sensitive links.

### From a problem to a working setup

> When I put on Bluetooth headphones for calls, my Mac switches microphones. Keep using the MacBook mic and turn down my music during calls.

The goal is to let you describe the problem without knowing which utilities to install. In this example, Assistant would suggest **Sound** for the microphone and **Mixer** for the music app. It would show what’s missing, explain the permissions and let you approve or skip each change.

The plan is to give the Swift utilities a shared API so Assistant can apply the steps you approve and check the result on your Mac. Recommendations, multi-step setup and automatic changes when a call starts are still on the roadmap.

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
