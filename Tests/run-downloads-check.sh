#!/bin/bash
# Только временные бандлы и file://. Положительная ветка с подставным codesign,
# отрицательная также с настоящим codesign на неподписанном приложении.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d "${TMPDIR:-/tmp}/downloads.XXXXXX")"
trap 'rm -rf -- "$OUT"' EXIT
mkdir -p "$OUT"/{scripts,bin,Catalog,Sources/Kit,Sources/Apps}
cp scripts/{prepare-downloads.py,check-no-seam.sh} "$OUT/scripts"
cp install.sh "$OUT/"
mkdir -p "$OUT/Resources"
cp -R Resources/Translations "$OUT/Resources/"
cp Sources/Kit/KitSigning.swift "$OUT/Sources/Kit"
cp Catalog/catalog.json "$OUT/Catalog"
for plist in Sources/Apps/*/Info.plist; do
  mkdir -p "$OUT/${plist%/*}"
  cp "$plist" "$OUT/$plist"
done
export FLAG="$OUT/called"
for name in launchctl open gh; do
  printf '#!/bin/bash\ntouch "$FLAG"\nexit 1\n' >"$OUT/bin/$name"
done
cat >"$OUT/bin/curl" <<'EOF'
#!/bin/bash
exec /usr/bin/curl -q --proto '=file' "$@"
EOF
chmod +x "$OUT"/bin/*
export PATH="$OUT/bin:$PATH"
tool="$OUT/scripts/prepare-downloads.py"
"$tool" table >"$OUT/table"
[ "$(grep -c '\.app`' "$OUT/table")" = "$(plutil -extract apps raw -o - Catalog/catalog.json)" ]
! grep -E '(Bots|Mouse|Studio|Stash)\.app|https:' "$OUT/table" || exit 1
diff -u "$OUT/table" <(grep '^|' docs/downloads.md | sed -E 's/\[ZIP · [^]]+\]\([^)]+\)/Ожидает выпуска/g')
"$tool" table --language en >"$OUT/table.en"
diff -u "$OUT/table.en" <(grep '^|' docs/downloads.en.md | sed -E 's/\[ZIP · [^]]+\]\([^)]+\)/Pending release/g')
cd "$OUT"
# Изолируем запись без привязки к порядку утилит в каталоге.
python3 - <<'PYTHON'
from pathlib import Path
import json
path = Path("Catalog/catalog.json")
data = json.loads(path.read_text())
data["apps"] = [app for app in data["apps"] if app["id"] == "awake"]
path.write_text(json.dumps(data))
PYTHON
refuse() {
  local reason="$1"
  shift
  if "$tool" "$@" >out 2>log || [ -s out ] || ! grep -Fq "$reason" log; then
    cat out log
    echo "Нет ожидаемого отказа: $reason" >&2
    exit 1
  fi
}
for name in Bots Mouse Studio Stash; do
  refuse "$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')" package "$name.app"
done
app="Awake.app"
info="$app/Contents/Info.plist"
mkdir -p "$app/Contents/MacOS"
cp Sources/Apps/Awake/Info.plist "$info"
cp /usr/bin/true "$app/Contents/MacOS/Awake"
plutil -replace CFBundleShortVersionString -string "$(plutil -extract apps.0.version raw -o - Catalog/catalog.json)" "$info"
refuse 'Подпись' package "$app"
cat >bin/codesign <<'EOF'
#!/bin/bash
case "$1" in
  -d) echo 'flags=0x10000(runtime)' ;;
  --verify) [[ "$*" == *'identifier "local.utilitumus.app.awake" and certificate leaf = H"31e93f4b9e4ada7f6de82066c2194b35d92f7db4"'* ]] ;;
  *) exit 1 ;;
esac
EOF
chmod +x bin/codesign
refuse 'нужен центр' package "$app"
plutil -replace UtilitumusStandalone -bool true "$info"
plutil -replace UtilitumusDevBuild -bool true "$info"
refuse 'сборка для разработки' package "$app"
plutil -remove UtilitumusDevBuild "$info"
"$tool" package "$app"
refuse 'Errno 17' package "$app"
refuse 'Контрольная сумма' table Awake.zip
plutil -replace apps.0.sha256 -string "$(shasum -a 256 Awake.zip | cut -d' ' -f1)" Catalog/catalog.json
"$tool" table --language en Awake.zip >english
grep -Fq 'Stay Awake' english
grep -Fq "$(plutil -extract apps.0.url raw -o - Catalog/catalog.json)" english
"$tool" table Awake.zip >table
[ "$(grep -c 'https:' table)" = 1 ]
grep -Fq "$(plutil -extract apps.0.url raw -o - Catalog/catalog.json)" table
# Проверка блокировки в том же домене, но только во временном доме.
mkdir -p home/Library apps
plutil -replace apps.0.url -string "file://$OUT/Awake.zip" Catalog/catalog.json
python3 - <<'PYTHON'
import os, fcntl, subprocess
from pathlib import Path
root = Path.cwd()
with open("home/Library/.local.utilitumus.app.awake.standalone.lock", "w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    result = subprocess.run(["bash", "install.sh", "awake"], capture_output=True, text=True,
                            env=dict(os.environ, HOME=str(root/"home"), INSTALL_DIR=str(root/"apps"),
                                     CATALOG_URL=(root/"Catalog/catalog.json").as_uri()))
    assert result.returncode and "Заверши отдельное приложение" in result.stderr, result
    assert not list((root/"apps").rglob("*.app"))
PYTHON
plutil -replace apps.0.url -string 'https://example.org/Awake.zip' Catalog/catalog.json
refuse 'запись каталога' table Awake.zip
[ ! -e "$FLAG" ]
echo "OK: список, упаковка, проверка подписи, версии без центра, контрольной суммы и адреса"
