#!/bin/bash
source "$(dirname "$0")/lib/check-limit.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
cp Tests/BrightnessCheck.swift "$out/main.swift"
swiftc -target "arm64-apple-macos$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Info.plist)" \
  -D KIT_TEST_DEFAULTS -o "$out/check" "$out/main.swift" \
  $(find Sources/Kit Sources/Modules/Brightness -name '*.swift' | LC_ALL=C sort) \
  -framework SwiftUI -framework AppKit
KIT_TEST_SUITE="local.utilitumus.test.brightness.$$" "$out/check"
