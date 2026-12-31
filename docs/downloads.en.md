# Standalone utilities for Mac

[Project overview](../README.md) · [Русский](downloads.md) · [Report a bug](../CONTRIBUTING.md)

Each utility can run on its own without the Utilitumus launcher. You need a Mac with Apple silicon and macOS 14.2 or later.

**Standalone downloads are pending.** Links will appear here once each standalone build has been released and verified. Older archives on GitHub Releases may require the launcher. While the repository is private, only people with repository access can download release files.

| Utility | Application | Standalone download |
| --- | --- | --- |
| App Stash | `Stash.app` | Pending release |
| Battery | `Power.app` | Pending release |
| Bots | `Bots.app` | Pending release |
| Brightness | `Brightness.app` | Pending release |
| Browser | `Browser.app` | Pending release |
| Clipboard | `Clipboard.app` | Pending release |
| Fans | `Fans.app` | Pending release |
| Keyboard | `Keyboard.app` | Pending release |
| Menu Bar | `Menubar.app` | Pending release |
| Mixer | `Mixer.app` | Pending release |
| Mouse | `Mouse.app` | Pending release |
| Read Aloud | `Speak.app` | Pending release |
| Sound | `Sound.app` | Pending release |
| Stay Awake | `Awake.app` | Pending release |
| System Load | `Load.app` | Pending release |
| Voice | `Voice.app` | Pending release |
| Windows | `Windows.app` | Pending release |

## Move to the launcher

The link at the bottom of a standalone window downloads Utilitumus when the launcher is absent. You can keep using just the standalone utility. For central updates, quit the standalone app with ⌘Q, open Utilitumus and install the same utility from the Store. The two versions share preferences. macOS may ask for permissions again. Check the managed app before removing the separate copy.

## Install a verified build

1. Once a link is available, download the ZIP from the table. Compare its SHA-256 digest with the `sha256` field for that utility in the [catalog](../Catalog/catalog.json). For Awake, run `shasum -a 256 ~/Downloads/Awake.zip`. Stop if the values differ.
2. Extract the archive in Downloads. Verify the signature before opening the app. In the example below, replace `Awake.app` with the filename in the Application column and `awake` with the same filename in lowercase without `.app`.
3. If verification succeeds, move the app to `/Applications` or `~/Applications` and open it. The launcher reserves `/Applications/Utilitumus` for apps it manages. If the launcher already runs this utility, avoid starting a second copy.

```bash
codesign --verify --deep --strict \
  -R='identifier "local.utilitumus.app.awake" and certificate leaf = H"31e93f4b9e4ada7f6de82066c2194b35d92f7db4"' \
  ~/Downloads/Awake.app
```

If verification fails, do not open the app. Utilitumus uses a self-signed certificate, so macOS may ask for confirmation in **System Settings → Privacy & Security**.

## Prepare the table for a release

From the repository root, run `scripts/prepare-downloads.py package build/apps/Awake.app` on a newly signed build. The script creates `Awake.zip` alongside the app and prints its SHA-256 digest. It refuses to overwrite an existing archive. Packaging leaves the catalog unchanged and publishes nothing.

After release, check that the files are available on GitHub. Download the release ZIPs into a separate directory and pass all of them to the script together, for example with `scripts/prepare-downloads.py table build/downloads/*.zip`. The script generates the Russian table. Match rows by application filename and use only the verified URLs from its output for the English table. Running `scripts/prepare-downloads.py table` without archives produces a list without links.

The script runs locally. It checks each release URL and SHA-256 digest against the catalog and calls `install.sh <id> --check-standalone` with a local source. Verification covers the app and helper signatures, version and signed standalone launch flag. If any check fails, the script prints no table. Personal utilities are excluded.
