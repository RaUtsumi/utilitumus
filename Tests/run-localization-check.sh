#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export KIT_TEST_SUITE="local.utilitumus.test.language.$$"
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
bundle="$root/Language.app/Contents"
mkdir -p "$bundle"/{MacOS,Resources}
cp -R Resources/Translations "$bundle/Resources/"
python3 - <<'PY'
import json, re
from pathlib import Path
seen = set()
def unique(pairs):
    for key, row in pairs:
        assert key and key not in seen, key
        seen.add(key)
        assert isinstance(row, list) and len(row) == 2 and all(isinstance(s, str) and s.strip() for s in row), key
        markers = lambda s: re.findall(r'%[@d]', s)
        assert all(markers(s) == markers(key) for s in row), key
    return dict(pairs)
for path in Path('Resources/Translations').glob('*.json'):
    json.loads(path.read_text(), object_pairs_hook=unique)
missing = set()
for path in Path('Sources').rglob('*.swift'):
    for key in re.findall(r'localized(?:UI|Format)\("([^"\\\n]+)"[,)]', path.read_text()):
        if re.search('[А-Яа-яЁё]', key) and key not in seen:
            missing.add(key)
assert not missing, sorted(missing)
browser = Path('Sources/Modules/Browser/BrowserPicker.swift').read_text()
browser_keys = set().union(*(json.loads(Path('Resources/Translations', name).read_text())
                             for name in ('dynamic.json', 'remaining.json')))
missing = set(re.findall(r'copyText\("([^"]+)"', browser)) - browser_keys
assert not missing, sorted(missing)
print(f'{len(seen)} Russian keys with English and Spanish translations')
PY
swiftc "-j${UTILITUMUS_SWIFT_JOBS:-2}" -target arm64-apple-macos14.2 -D KIT_TEST_DEFAULTS -parse-as-library \
    Sources/Kit/KitDefaults.swift Sources/Kit/Localization.swift Tests/LocalizationCheck.swift -o "$bundle/MacOS/Language"
"$bundle/MacOS/Language"
