#!/bin/bash
# Только тестовый домен и временная папка. KIT_TEST_DEFAULTS отключает AX, Carbon и наблюдение за мышью.
source "$(dirname "$0")/lib/check-limit.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/windows-check.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/home/Library"
target="arm64-apple-macos$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Info.plist)"
swiftc "-j${UTILITUMUS_SWIFT_JOBS:-2}" -target "$target" -D KIT_TEST_DEFAULTS -o "$work/check" Tests/WindowsCheck.swift \
  Sources/Apps/Windows/WindowsModule.swift $(find Sources/Kit Sources/Modules/Windows -name '*.swift')
env KIT_TEST_SUITE="local.utilitumus.test.windows.$$" CFFIXED_USER_HOME="$work/home" HOME="$work/home" "$work/check"
