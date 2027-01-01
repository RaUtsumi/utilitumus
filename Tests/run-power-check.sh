#!/bin/bash
source "$(dirname "$0")/lib/check-limit.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/battery-check.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT
export KIT_TEST_SUITE="local.utilitumus.test.power.$$"
swiftc "-j${UTILITUMUS_SWIFT_JOBS:-2}" -whole-module-optimization -D KIT_TEST_DEFAULTS -parse-as-library -o "$OUT/check" \
  $(find Sources/Kit Sources/Modules/Power -name '*.swift' | LC_ALL=C sort) \
  Sources/Apps/Power/PowerModule.swift Tests/PowerCheck.swift
HOME="$OUT" CFFIXED_USER_HOME="$OUT" "$OUT/check"
