# Подключается из корня проекта. Общий Kit содержит BotRegistry из Нагрузки.
BUNDLE_NOTICE_INPUTS=(scripts/bundle-notices.sh LICENSE docs/licenses/lambscape-MIT.txt)
for notice in "${BUNDLE_NOTICE_INPUTS[@]}"; do
  if [ ! -f "$notice" ] || [ ! -s "$notice" ]; then
    echo "Нет файла для упаковки лицензий: $notice" >&2
    return 1
  fi
done

copy_bundle_notices() {
  local dir="$1/Contents/Resources/Licenses"
  mkdir -p "$dir" &&
    cp LICENSE "$dir/GPL-3.0.txt" &&
    cp docs/licenses/lambscape-MIT.txt "$dir/"
}

check_voice_notices() {
  /usr/bin/python3 -I -B - "$1" <<'PY'
import hashlib
import json
import sys
from pathlib import Path

# Обновлять вместе с проверенным sources.json. Удаление строки вместе с файлом
# иначе прошло бы проверку. Хеши внутри индекса относятся к текстам в бандле.
index_sha = "9b79cc3fd64ba4e24f34185634e910e96bf8d4677855a81c11d4c7003c6ac922"
root = Path(sys.argv[1])

def check(name, expected):
    path = root / name
    if path.is_symlink() or not path.is_file():
        sys.exit(f"Voice: нет обычного файла уведомлений {path}")
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        sys.exit(f"Voice: не совпадает SHA-256 файла {path}")
    return data

if root.is_symlink() or not root.is_dir():
    sys.exit(f"Voice: нет папки уведомлений {root}")
entries = json.loads(check("sources.json", index_sha))
for entry in entries:
    check(entry["file"], entry["sha256"])
extra = {p.name for p in root.iterdir()} - {e["file"] for e in entries} - {"sources.json"}
if extra:
    sys.exit(f"Voice: файлы вне индекса в {root}: {', '.join(sorted(extra))}")
PY
}
