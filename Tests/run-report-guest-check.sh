#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d /tmp/utilitumus-guest.XXXXXXXX)"
trap 'rm -rf "$out"' EXIT
mkdir "$out/home"
target="arm64-apple-macos$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Info.plist)"
files=()
while IFS= read -r f; do files+=("$f"); done < <(find Sources/Kit -name '*.swift' | LC_ALL=C sort)
swiftc -j2 -whole-module-optimization -Onone -parse-as-library -target "$target" \
  -D KIT_TEST_DEFAULTS -D REPORT_GUEST_TEST Tests/ReportIntegrationCheck.swift "${files[@]}" -o "$out/guest"
env -i PATH=/usr/bin:/bin HOME="$out/home" CFFIXED_USER_HOME="$out/home" TMPDIR="$out/" \
  KIT_TEST_SUITE="local.utilitumus.test.guest.$$" KIT_STAND_WINDOW_HIDDEN=1 \
  UTILITUMUS_REPORTS_DIR="$out/data" "$out/guest"
