# Install a utility on your Mac

[Project overview](../README.md) · [Russian](downloads.md) · [Report a bug](../CONTRIBUTING.md)

Requires Apple silicon and macOS 14.2 or later. All three installation methods use the same [catalog](../Catalog/catalog.json).

To run one utility without the Center, [download its ZIP](#direct-launch-from-a-zip) or [install it from Terminal](#terminal). You don’t need to download the other tools or pay for an AI subscription. [Where Utilitumus is headed](../README.md#from-a-problem-to-a-working-setup)

## Store

[Download Utilitumus.zip](https://github.com/RaUtsumi/utilitumus/releases/latest/download/Utilitumus.zip), [install the launcher](../README.md#get-started) and click **＋** next to the utility in the **Store**. Installed utilities keep running when you quit the launcher.

## Terminal

You can install one utility without installing the launcher. From the root of a local copy of this repository, run the first command to check the Stay Awake archive and preview the installation paths. Run the second only if you want to install it.

```bash
bash install.sh awake --dry-run
bash install.sh awake
```

Replace `awake` with the catalog ID, for example `fans` or `brightness`. Keep the ID in both commands. With no ID, [the installer](../install.sh) installs the launcher.

The installer checks the archive and signature, puts `Awake.app` in `/Applications/Utilitumus/` and registers a per-user LaunchAgent. Open the installed app in Finder to ask the service to show its window. Each utility still needs its own permissions.

## Direct launch from a ZIP

Download a single utility and open it from Finder. This mode works without the Center or a login service. Install updates manually.

| Utility | Application | Standalone download |
| --- | --- | --- |
| Battery | `Power.app` | [ZIP · 1.0.1](https://github.com/RaUtsumi/utilitumus/releases/download/power-v1.0.1/Power.zip) |
| Brightness | `Brightness.app` | [ZIP · 1.0.1](https://github.com/RaUtsumi/utilitumus/releases/download/brightness-v1.0.1/Brightness.zip) |
| Browser | `Browser.app` | [ZIP · 1.3.2](https://github.com/RaUtsumi/utilitumus/releases/download/browser-v1.3.2/Browser.zip) |
| Clipboard | `Clipboard.app` | [ZIP · 1.4.7](https://github.com/RaUtsumi/utilitumus/releases/download/clipboard-v1.4.7/Clipboard.zip) |
| Fans | `Fans.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/fans-v1.3.1/Fans.zip) |
| Keyboard | `Keyboard.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/keyboard-v1.3.1/Keyboard.zip) |
| Menu Bar | `Menubar.app` | [ZIP · 1.0.1](https://github.com/RaUtsumi/utilitumus/releases/download/menubar-v1.0.1/Menubar.zip) |
| Mixer | `Mixer.app` | [ZIP · 1.4.4](https://github.com/RaUtsumi/utilitumus/releases/download/mixer-v1.4.4/Mixer.zip) |
| Read Aloud | `Speak.app` | [ZIP · 1.3.0](https://github.com/RaUtsumi/utilitumus/releases/download/speak-v1.3.0/Speak.zip) |
| Sound | `Sound.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/sound-v1.3.1/Sound.zip) |
| Stay Awake | `Awake.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/awake-v1.3.1/Awake.zip) |
| System Load | `Load.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/load-v1.3.1/Load.zip) |
| Voice | `Voice.app` | [ZIP · 1.3.1](https://github.com/RaUtsumi/utilitumus/releases/download/voice-v1.3.1/Voice.zip) |
| Windows | `Windows.app` | [ZIP · 1.0.5](https://github.com/RaUtsumi/utilitumus/releases/download/windows-v1.0.5/Windows.zip) |

<details>
<summary>Verify a standalone ZIP and switch to the Center</summary>

## Move to the launcher

The link at the bottom of a standalone window downloads Utilitumus when the launcher is absent. You can keep using just the standalone utility. For central updates, quit the standalone app with ⌘Q, open Utilitumus and install the same utility from the Store. The two versions share preferences. macOS may ask for permissions again. Check the managed app before removing the separate copy.

## Install a verified build

1. Download the ZIP from the table. Compare its SHA-256 digest with the `sha256` field for that utility in the [catalog](../Catalog/catalog.json). For Awake, run `shasum -a 256 ~/Downloads/Awake.zip`. Stop if the values differ.
2. Extract the archive in Downloads. Verify the signature before opening the app. In the example below, replace `Awake.app` with the filename in the Application column and `awake` with the same filename in lowercase without `.app`.
3. If verification succeeds, move the app to `/Applications` or `~/Applications` and open it. The Store and Terminal installer reserve `/Applications/Utilitumus` for apps it manages. If the launcher already runs this utility, avoid starting a second copy.

```bash
codesign --verify --deep --strict \
  -R='identifier "local.utilitumus.app.awake" and certificate leaf = H"31e93f4b9e4ada7f6de82066c2194b35d92f7db4"' \
  ~/Downloads/Awake.app
```

If verification fails, do not open the app. Utilitumus uses a self-signed certificate, so macOS may ask for confirmation in **System Settings → Privacy & Security**.

</details>

## Prepare the table for a release

From the repository root, run `scripts/prepare-downloads.py package build/apps/Awake.app` on a newly signed build. The script creates `Awake.zip` alongside the app and prints its SHA-256 digest. It refuses to overwrite an existing archive. Packaging leaves the catalog unchanged and publishes nothing.

After release, check that the files are available on GitHub. Download the release ZIPs into a separate directory and pass all of them to the script together, for example with `scripts/prepare-downloads.py table build/downloads/*.zip`. The default table is in Russian. Run `scripts/prepare-downloads.py table --language en build/downloads/*.zip` for the English table. Running `scripts/prepare-downloads.py table` without archives produces a list without links.

The script runs locally. It checks each release URL and SHA-256 digest against the catalog and calls `install.sh <id> --check-standalone` with a local source. Verification covers the app and helper signatures, version and signed standalone launch flag. If any check fails, the script prints no table. Personal utilities are excluded.
