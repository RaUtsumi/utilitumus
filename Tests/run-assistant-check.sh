#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swiftc Sources/App/Assistant/AssistantPlanner.swift Tests/AssistantCheck.swift -o "$work/check"
"$work/check" "$@"
swiftc Sources/App/Assistant/AssistantAccess.swift Tests/AssistantAccessCheck.swift -o "$work/access"
"$work/access" "$@"
