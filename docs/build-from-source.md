# Build Utilitumus from source

[Project overview](../README.md) · [Standalone downloads](downloads.en.md) · [Report a build problem](../CONTRIBUTING.md)

Use an Apple silicon Mac running macOS 14.2 or later, a native arm64 shell and recent Xcode Command Line Tools. The deployment target in [Info.plist](../Info.plist) sets the minimum runtime version. It does not pin a compiler or SDK version. Run the commands below from the repository root.

```bash
uname -m
xcrun --find swiftc
swiftc --version
xcrun --show-sdk-version
```

Expect `arm64` from the first command. The scripts use the macOS SDK, Swift, Apple system frameworks and `codesign`. No project signing certificate is needed for the local builds below.

| Goal | Build path | Requires `Vendor/` |
| --- | --- | --- |
| Compile the launcher and its bundled Links helper | `build.sh` | No |
| Preview an isolated utility window, including Voice | `scripts/dev.sh --alone` | No |
| Compile a utility with its declared helpers | `scripts/build-app.sh` | Only Voice |

## Compile the launcher without installing it

```bash
ADHOC_SIGN=1 NO_INSTALL=1 ./build.sh
codesign --verify --deep --strict build/Utilitumus.app
```

[build.sh](../build.sh) **replaces the entire output directory** (`build/` by default). Keep other artifacts elsewhere. If you set `BUILD_DIR`, use a dedicated disposable directory and adjust the verification path.

The output contains the launcher and `Contents/Helpers/Utilitumus Links.app`. Individual utilities are separate builds. The launcher compiles their UI sources without linking the Voice recognition engine. `NO_INSTALL=1` leaves the installed launcher untouched.

## Preview a utility in isolation

```bash
UTILITUMUS_DEV_DIR="$HOME/utilitumus-dev" scripts/dev.sh --alone awake
```

Use an absolute development path containing only ASCII letters, digits, slashes, dots, underscores and hyphens. This mode also uses Perl and `/usr/bin/python3`. Substitute a utility ID from the [catalog](../Catalog/catalog.json), such as `voice` or `windows`, for `awake`.

The script builds a separate development app and prints a launch command. Use the entire printed command so the preview gets its temporary home and test preferences. It does not install an agent or connect to the launcher. It omits nested helpers and restricts access to live system features. Use it for the UI, including the Voice screen without recognition. The regular launcher-connected modes of [dev.sh](../scripts/dev.sh) require the project signing identity.

## Compile a complete utility bundle

```bash
scripts/build-app.sh awake Awake 0.0.1 build-local/apps
codesign --verify --deep --strict build-local/apps/Awake.app
```

The arguments are the utility ID, the exact directory name under [Sources/Apps](../Sources/Apps), a numeric version and the output directory. Here `0.0.1` is a local example. The script replaces the named app in that directory and includes any helpers declared in its manifest. It does not install or launch the app.

[build-app.sh](../scripts/build-app.sh) looks for the `Utilitumus Signing` identity and falls back to ad hoc signing when it is absent. A full build uses normal app identifiers and preferences. Starting it can affect an existing installation. Use the isolated preview for UI experiments.

## Prepare Voice dependencies

A clean clone omits `Vendor/`. The [Voice manifest](../Sources/Apps/Voice/manifest.json) lists the static libraries and include directory for the [C helper](../Sources/VoiceHelper/main.c). The full utility build expects those files to exist. Run the fetch step first with network access.

```bash
scripts/fetch-sherpa.sh
scripts/build-app.sh voice Voice 0.0.1 build-local/apps
codesign --verify --deep --strict build-local/apps/Voice.app
```

[fetch-sherpa.sh](../scripts/fetch-sherpa.sh) downloads the sherpa-onnx v2.0.1 arm64 static archive and C API header from GitHub. It uses `curl`, `shasum` and `tar`, checks the downloads against pinned SHA-256 values and prepares `Vendor/sherpa-onnx/`. Stop on a download or digest error. The helper uses Clang and links the static libraries listed in the manifest, including ONNX Runtime.

Speech models are separate downloads selected in Voice after installation. [VoiceTypes.swift](../Sources/Modules/Voice/UI/VoiceTypes.swift) lists GigaAM v3 and Parakeet v3 with archive hashes and license labels. Neither model is needed to compile the app.

## What verification covers

Run each verification command only after its build succeeds. A successful `codesign --verify` checks bundle integrity. It does not establish the release signer's identity. The installer and XPC peers enforce additional [signing requirements](../Sources/Kit/KitSigning.swift). Ad hoc builds cannot serve as trusted release updates or demonstrate integration with signed services. macOS permissions may need to be granted again after a rebuild.

The project includes the [GNU GPL v3](../LICENSE). The [README](../README.md) identifies lambscape and sherpa-onnx. Before redistributing binaries, review the upstream license texts and notices for the exact dependencies you include, including the static libraries linked into Voice. Review model terms separately if you distribute model files.

## Keeping a Mac responsive

The launcher, utility builds and incremental checks default to two Swift compiler jobs. Set `UTILITUMUS_SWIFT_JOBS=1` for a tighter limit. The development script builds selected utilities one at a time.

Use the shared slot for heavy commands in separate terminals or worktrees. Every participating command must use the wrapper. Tests acquire their usual resource lock first, so waiting for that resource consumes no build slot.

```bash
NO_INSTALL=1 ADHOC_SIGN=1 scripts/queued.py ./build.sh
Tests/with-check-lock.sh scripts/queued.py bash Tests/run-windows-check.sh
```

The slot uses a local file lock under the current user's Library/Caches. It serializes participating commands without imposing an order on independent terminals. For a fixed order, run commands from one list in sequence. The wrapper passes through the command's exit status. Run it once per top-level command. Do not nest it. Test-specific timeouts start after the lock is available.
