#!/bin/bash
# Локальный каталог, утилиты, ресурсы и, при передаче пути, сайт.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - "$@" <<'PY'
import json, re, sys
from pathlib import Path

def check(label, values):
    actual = sorted(values)
    if actual != expected:
        raise SystemExit(f"{label}: {actual}, expected {expected}")

expected = sorted(p.parent.name.lower() for p in Path('Sources/Apps').glob('*/Info.plist'))
if not expected or set(expected).intersection({'stash', 'bots', 'studio', 'mouse'}):
    raise SystemExit(f"Unexpected utility list: {expected}")
check('catalog', [app['id'] for app in json.loads(Path('Catalog/catalog.json').read_text())['apps']])
check('modules', [p.name.lower() for p in Path('Sources/Modules').iterdir() if p.is_dir()])
check('icons', [p.stem.lower() for p in Path('Resources/AppIcons').glob('*.icns')])
groups = re.findall(r'modules:\s*\[([^\]]+)\]', Path('Sources/Kit/ModuleCategory.swift').read_text())
check('store groups', [name for group in groups for name in re.findall(r'\.(\w+)', group)])
if len(sys.argv) > 1:
    for lang in ('ru', 'en'):
        check(lang, [p.parent.name for p in (Path(sys.argv[1])/lang).glob('*/index.html')])
print(f"OK: {len(expected)} utilities")
PY
