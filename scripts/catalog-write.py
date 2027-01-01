"""Local catalog transaction shared by release-app.sh and release-all.sh."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import stat
import sys
import tempfile

LIVE = Path("Catalog/catalog.json")
LOCK_FD = 9  # Open in the calling shell, so it stays locked through git add/commit/push.


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    if not stat.S_ISREG(path.lstat().st_mode):
        sys.exit(f"Ожидался обычный файл: {path}")
    return path.read_bytes()


def check_base(expected):
    if digest(read(LIVE)) != expected:
        sys.exit("Каталог изменился. Сверь актуальную версию и подготовь выпуск заново.")


def main(command, prepared, *hashes):
    if command == "snapshot" and not hashes:
        data = read(LIVE)
        with prepared.open("xb") as output:
            output.write(data)
        print(digest(data))
        return
    if command not in ("lock", "replace") or len(hashes) != 2:
        sys.exit("Неизвестная операция с каталогом")
    base, result = hashes
    # A lock on catalog.json itself would be lost by the next rename.
    if not os.path.samestat(os.fstat(LOCK_FD), LIVE.parent.stat()):
        sys.exit("Неверный дескриптор папки каталога")
    try:
        fcntl.flock(LOCK_FD, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("Каталог занят другим выпуском. Дождись его завершения и повтори проверку.")
    data = read(prepared)
    if digest(data) != result:
        sys.exit("Подготовленный каталог изменился. Подготовь выпуск заново.")
    if any(a["id"] in ("bots", "mouse", "studio", "stash") for a in json.loads(data)["apps"]):
        sys.exit("В подготовленном каталоге есть исключённая утилита.")
    check_base(base)
    if command == "lock":
        return

    # Same filesystem, complete writes only. Never copy a stale file over a newer catalog.
    with tempfile.NamedTemporaryFile(dir=LIVE.parent, prefix=".catalog-", delete=False) as tmp:
        path = Path(tmp.name)
        try:
            tmp.write(data)
            tmp.flush()
            os.fchmod(tmp.fileno(), stat.S_IMODE(LIVE.stat().st_mode))
            os.fsync(tmp.fileno())
            tmp.close()
            check_base(base)
            os.replace(path, LIVE)
        finally:
            path.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main(sys.argv[1], Path(sys.argv[2]), *sys.argv[3:])
    except OSError as error:
        sys.exit(f"Ошибка записи каталога: {error}")
