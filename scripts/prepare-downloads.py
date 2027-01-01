#!/usr/bin/env python3
"""Локальная упаковка и таблица проверенных загрузок. Сеть и launchd не нужны."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# Older catalog entries retain the repository name used when they were released.
RELEASES = ("https://github.com/RaUtsumi/utilitumus/releases/download",
            "https://github.com/IvanSSpace/utilitumus/releases/download")


def public_apps():
    catalog = json.loads((ROOT / "Catalog/catalog.json").read_text())
    if catalog["schema"] != 1:
        raise ValueError("Неизвестная схема каталога")
    apps = {}
    for entry in catalog["apps"]:
        key, version = entry["id"], entry["version"]
        name = Path(entry["url"]).stem
        if (key in apps or key in ("bots", "mouse", "studio", "stash") or not re.fullmatch("[A-Za-z][A-Za-z0-9]*", name)
                or key != name.lower() or not re.fullmatch(r"[0-9]+(\.[0-9]+)*", version)
                or entry["url"] not in {f"{base}/{key}-v{version}/{name}.zip" for base in RELEASES}):
            raise ValueError(f"Проверь запись каталога для {key}")
        info = plistlib.loads((ROOT / f"Sources/Apps/{name}/Info.plist").read_bytes())
        if info["CFBundleIdentifier"] != f"local.utilitumus.app.{key}":
            raise ValueError(f"Идентификатор {name} расходится с каталогом")
        apps[key] = dict(entry, name=name, title=info["CFBundleDisplayName"])
    return apps


def verify(archive, entry):
    # Подменяем только URL. Установщик сам сверяет хэш, состав, подпись, помощников и версию.
    with tempfile.TemporaryDirectory() as tmp:
        catalog = Path(tmp) / "catalog.json"
        local = dict(entry, url=archive.resolve().as_uri())
        catalog.write_text(json.dumps({"schema": 1, "apps": [local]}))
        env = dict(os.environ, HOME=tmp, INSTALL_DIR=tmp, TMPDIR=tmp, CATALOG_URL=catalog.as_uri())
        subprocess.run(["bash", ROOT / "install.sh", entry["id"], "--check-standalone"],
                       env=env, check=True, stdout=subprocess.DEVNULL)


def package(app, entry):
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    target = app.with_suffix(".zip")
    subprocess.run([ROOT / "scripts/check-no-seam.sh", app], check=True)
    with tempfile.TemporaryDirectory(dir=app.parent) as tmp:
        archive = Path(tmp) / target.name
        subprocess.run(["ditto", "-c", "-k", "--keepParent", app, archive], check=True)
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        version = info["CFBundleShortVersionString"]
        verify(archive, dict(entry, version=version, sha256=digest))
        # Атомарно, без замены уже подготовленного архива.
        os.link(archive, target)
        print(f"{target}  {version}  SHA-256 {digest}")


def table(apps, archives, language="ru"):
    english = language == "en"
    titles = {}
    if english:
        for source in sorted((ROOT / "Resources/Translations").glob("*.json")):
            for key, row in json.loads(source.read_text()).items():
                titles.setdefault(key, row[0])
        for entry in apps.values():
            entry["title"] = titles[entry["title"]]
    ready = set()
    for archive in archives:
        entry = apps[archive.stem.lower()]
        if archive.name != entry["name"] + ".zip":
            raise ValueError(f"Неверное имя архива {archive}")
        verify(archive, entry)
        ready.add(entry["id"])
    print("| Utility | Application | Standalone download |" if english
          else "| Утилита | Приложение | Скачать без центра |")
    print("| --- | --- | --- |")
    for entry in sorted(apps.values(), key=lambda item: item["title"]):
        action = "Pending release" if english else "Ожидает выпуска"
        if entry["id"] in ready:
            action = f"[ZIP · {entry['version']}]({entry['url']})"
        print(f"| {entry['title']} | `{entry['name']}.app` | {action} |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("package").add_argument("app", type=Path)
    render = commands.add_parser("table")
    render.add_argument("--language", choices=("ru", "en"), default="ru")
    render.add_argument("archives", nargs="*", type=Path)
    args = parser.parse_args()
    apps = public_apps()
    if args.command == "package":
        entry = apps[args.app.stem.lower()]
        if args.app.name != entry["name"] + ".app" or args.app.is_symlink():
            raise ValueError("Нужен бандл публичной утилиты")
        package(args.app.resolve(), entry)
    else:
        table(apps, args.archives, args.language)


if __name__ == "__main__":
    try:
        main()
    except (KeyError, ValueError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"Подготовка прервана: {error}")
