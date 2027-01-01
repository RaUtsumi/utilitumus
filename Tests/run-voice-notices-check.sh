#!/bin/bash
# Только временная копия. Некорректный помощник останавливает даже успешный
# сценарий до обращения к установщику, сертификату и компилятору.
set -euo pipefail
cd "$(dirname "$0")/.."
fx="$(mktemp -d "${TMPDIR:-/tmp}/voice notices.XXXXXXXX")"
trap 'rm -rf -- "$fx"' EXIT
mkdir -p "$fx"/{scripts,docs,Sources/Kit,Sources/Apps/Voice,Sources/Modules/Voice}
cp scripts/{build-app,bundle-notices}.sh "$fx/scripts/"
mkdir -p "$fx/Resources/AppIcons"
cp Resources/AppIcons/Voice.icns "$fx/Resources/AppIcons/"
cp LICENSE "$fx/"
cp -R docs/licenses "$fx/docs/"
cp Sources/Kit/KitSigning.swift "$fx/Sources/Kit/"
cp Sources/Apps/Voice/Info.plist "$fx/Sources/Apps/Voice/"
printf '%s\n' '{"helpers":[{"kind":"stop-before-build","path":"unused","identifier":"local.utilitumus.test"}]}' > "$fx/Sources/Apps/Voice/manifest.json"
cd "$fx"
unset UTILITUMUS_DEV_CACHE UTILITUMUS_BUILD_CACHE
dir=docs/licenses/voice
file="$dir/date-MIT.txt"

expect_stop() {
  if bash scripts/build-app.sh voice Voice 0.0.1 "$fx/out" >log 2>&1; then
    echo "ПРОВАЛ: сборка продолжилась"; exit 1
  fi
  grep -Fq "$1" log || { cat log; exit 1; }
  echo "OK  $1"
}

expect_stop 'stop-before-build'
mv "$file" saved
expect_stop "Voice: нет обычного файла уведомлений $file"
cp saved "$file"
echo X >> "$file"
expect_stop "Voice: не совпадает SHA-256 файла $file"
mv saved "$file"
# Удаление текста вместе с его записью тоже должно блокировать сборку.
mv "$file" saved
/usr/bin/python3 -I -B - "$dir/sources.json" <<'PYTHON'
import json, sys
from pathlib import Path
index = Path(sys.argv[1])
index.write_text(json.dumps([r for r in json.loads(index.read_bytes()) if r["file"] != "date-MIT.txt"]))
PYTHON
expect_stop "Voice: не совпадает SHA-256 файла $dir/sources.json"
