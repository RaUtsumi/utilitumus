#!/bin/bash
source "$(dirname "$0")/lib/check-limit.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/utility-menu-lang.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
bundle="$work/MenuTest.app/Contents"
mkdir -p "$bundle"/{MacOS,Resources} "$work/home/Library"
cp -R Resources/Translations "$bundle/Resources/"
swiftc -j2 -parse-as-library -D KIT_TEST_DEFAULTS -target arm64-apple-macos14.2 \
    -o "$bundle/MacOS/MenuTest" Tests/UtilityMenuLanguageCheck.swift Sources/Modules/Power/UI/BatteryWire.swift $(find Sources/Kit -name '*.swift')
env KIT_TEST_SUITE="local.utilitumus.test.menulang.$$" CFFIXED_USER_HOME="$work/home" HOME="$work/home" "$bundle/MacOS/MenuTest"
