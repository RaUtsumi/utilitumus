# Install a utility on your Mac

[Project overview](../README.md) · [Russian](downloads.md) · [Report a bug](../CONTRIBUTING.md)

Requires Apple silicon and macOS 14.2 or later. Both installation methods use the same [catalog](../Catalog/catalog.json).

Use [Terminal](#terminal) to install just one utility without the launcher. You don’t need to download the other tools or pay for an AI subscription. [Where Utilitumus is headed](../README.md#where-utilitumus-is-headed)

## Store

[Download Utilitumus.zip](https://github.com/RaUtsumi/utilitumus/releases/latest/download/Utilitumus.zip), [install the launcher](../README.md#install-utilitumus) and click **＋** next to the utility in the **Store**. Installed utilities keep running when you quit the launcher.

## Terminal

You can install one utility without installing the launcher. From the root of a local copy of this repository, run the first command to check the Stay Awake archive and preview the installation paths. Run the second only if you want to install it.

```bash
bash install.sh awake --dry-run
bash install.sh awake
```

Replace `awake` with the catalog ID, for example `fans` or `brightness`. Keep the ID in both commands. With no ID, [the installer](../install.sh) installs the launcher.

The installer checks the archive and signature, puts `Awake.app` in `/Applications/Utilitumus/` and registers a per-user LaunchAgent. Open the installed app in Finder to ask the service to show its window. Each utility still needs its own permissions.

## Direct launch from a ZIP

The status below applies only to opening an extracted app without first installing a service. All 14 utilities are available through the Store and Terminal. None of the current utility ZIPs supports direct launch on its own. The 0.10.0 source includes this feature.

| Utility | Application | Standalone download |
| --- | --- | --- |
| Battery | `Power.app` | Pending release |
| Brightness | `Brightness.app` | Pending release |
| Browser | `Browser.app` | Pending release |
| Clipboard | `Clipboard.app` | Pending release |
| Fans | `Fans.app` | Pending release |
| Keyboard | `Keyboard.app` | Pending release |
| Menu Bar | `Menubar.app` | Pending release |
| Mixer | `Mixer.app` | Pending release |
| Read Aloud | `Speak.app` | Pending release |
| Sound | `Sound.app` | Pending release |
| Stay Awake | `Awake.app` | Pending release |
| System Load | `Load.app` | Pending release |
| Voice | `Voice.app` | Pending release |
| Windows | `Windows.app` | Pending release |

<details>
<summary>After a standalone ZIP is released — installation and migration</summary>

## Move to the launcher

The link at the bottom of a standalone window downloads Utilitumus when the launcher is absent. You can keep using just the standalone utility. For central updates, quit the standalone app with ⌘Q, open Utilitumus and install the same utility from the Store. The two versions share preferences. macOS may ask for permissions again. Check the managed app before removing the separate copy.

## Install a verified build

1. Once a link is available, download the ZIP from the table. Compare its SHA-256 digest with the `sha256` field for that utility in the [catalog](../Catalog/catalog.json). For Awake, run `shasum -a 256 ~/Downloads/Awake.zip`. Stop if the values differ.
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
