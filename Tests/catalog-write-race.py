"""Run with python3 -IB Tests/catalog-write-race.py. No Git or release script is invoked."""
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


def fragment(mode):
    """Exercise the actual catalog-only commands and Bash quoting, with pipe barriers."""
    src = (ROOT / f"scripts/release-{mode}.sh").read_text()
    single = mode == "app"
    snapshot = src[src.index("CATALOG_BASE="):src.index('CATALOG_NEXT="$CATALOG_BASE"') + len('CATALOG_NEXT="$CATALOG_BASE"')]
    start = src.index('CATALOG_NEXT="$(python3')
    end = src.index('")"', src.index('"$MIN_HUB"', start)) + 3
    edit = src[start:end]
    lock = src[src.index("exec 9< Catalog"):].splitlines()[:2]
    command = next(x.strip() for x in src.splitlines() if "scripts/catalog-write.py replace " in x)
    if single:
        command = command.split("if ! { ", 1)[1].split(" &&")[0]
        functions = src[src.index("run() {"):].split("\n}", 1)[0] + "\n}"
        apply = command
    else:
        functions = src[src.index("shell_quote() {"):src.index("# Для подсказки")]
        functions += src[src.index("PLAN=()"):src.index("RELEASED=()")]
        apply = command + '\neval "${PLAN[0]}"'
    assert command.startswith(("run python3 -I ", "add python3 -I "))
    assert "exec 9< Catalog" in lock and "catalog-write.py lock " in lock[1]
    assert "cp " not in src[src.index("catalog-write.py replace "):].split("git add", 1)[0]
    setup = '''
set -euo pipefail
WORK=$1
id=sample; name=Sample; version=1.10; notes=("тест")
ID=$id; NAME=$name; VERSION=$version; NOTES=("тест")
MIN_HUB=0.6; TAG=fake; ZIP="$WORK/$name.zip"; NEW_CATALOG="$WORK/catalog.json"
DRY_RUN=""
'''
    steps = [setup, functions, snapshot, edit]
    if not single:
        steps += ['id=peer; version=5.1', edit]
    steps += ['echo ready; read -r go', *lock, 'echo locked; read -r go',
              apply, 'echo replaced; read -r go']
    text = "\n".join(steps)
    for forbidden in ("git ", "gh ", "release create", "build-app.sh", "codesign", "ditto "):
        assert forbidden not in text, forbidden
    return text


class CatalogTest(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory(prefix="catalog race ")
        self.addCleanup(d.cleanup)
        self.root = Path(d.name)
        self.live = self.root / "Catalog/catalog.json"
        self.live.parent.mkdir()
        (self.root / "scripts").mkdir()
        shutil.copyfile(ROOT / "scripts/catalog-write.py", self.root / "scripts/catalog-write.py")
        self.seed()

    def seed(self, version="1.9", peer="5.0"):
        raw = json.dumps(dict(schema=1, apps=[dict(id="sample", version=version),
                                               dict(id="peer", version=peer)])).encode()
        self.live.write_bytes(raw)
        self.live.chmod(0o640)
        return raw

    def start(self, mode):
        work = Path(tempfile.mkdtemp(dir=self.root, prefix="stage ' "))
        (work / "Sample.zip").write_bytes(b"fiction")
        p = sp.Popen(["/bin/bash", "-c", fragment(mode), "fixture", str(work)],
                     cwd=self.root, stdin=sp.PIPE, stdout=sp.PIPE, stderr=sp.PIPE, text=True,
                     env=dict(PATH="/usr/bin:/bin", HOME=str(self.root), TMPDIR=str(self.root)))
        self.addCleanup(self.finish, p)
        p.stage = work / "catalog.json"
        self.expect(p, "ready")
        return p

    def finish(self, p):
        if not p.stdin.closed:
            p.stdin.close()
        p.wait(timeout=10)
        p.stdout.close()
        p.stderr.close()

    def expect(self, p, event):
        actual = p.stdout.readline().strip()
        if not actual:
            self.fail(f"missing {event}: {p.stderr.read()}")
        self.assertEqual(actual, event)

    def step(self, p, event):
        p.stdin.write("go\n")
        p.stdin.flush()
        if event in ("locked", "replaced"):
            self.expect(p, event)
        else:
            self.assertNotEqual(p.wait(timeout=10), 0)
            self.assertIn(event, p.stderr.read())

    def test_competing_writers(self):
        for winner, loser in (("app", "all"), ("all", "app"), ("all", "all"), ("app", "app")):
            with self.subTest(winner=winner, loser=loser):
                initial = self.seed()
                inode = self.live.stat().st_ino
                a, b, stale = self.start(winner), self.start(loser), self.start(loser)
                self.step(a, "locked")
                self.step(b, "занят другим выпуском")
                self.assertEqual(self.live.read_bytes(), initial)
                self.step(a, "replaced")
                self.assertNotEqual(inode, self.live.stat().st_ino)
                self.assertEqual(self.live.stat().st_mode & 0o777, 0o640)
                result = self.live.read_bytes()
                self.assertEqual([r["version"] for r in json.loads(result)["apps"]],
                                 ["1.10", "5.1" if winner == "all" else "5.0"])
                # Still locked after replacement, until Bash finishes the Git phase.
                self.step(stale, "занят другим выпуском")
                a.stdin.write("done\n")
                a.stdin.flush()
                self.assertEqual(a.wait(timeout=10), 0)
                self.assertEqual(self.live.read_bytes(), result)
                self.assertEqual(list(self.live.parent.iterdir()), [self.live])

    def test_stale_or_tampered(self):
        for mode in ("app", "all"):
            for when in ("ready", "locked"):
                for what in ("newer", "sibling", "prepared", "missing"):
                    with self.subTest(mode=mode, when=when, what=what):
                        expected = self.seed()
                        p = self.start(mode)
                        if when == "locked":
                            self.step(p, "locked")
                        if what == "prepared":
                            p.stage.write_bytes(b"{}")
                            error = "Подготовленный каталог изменился"
                        elif what == "missing":
                            p.stage.unlink()
                            error = "Ошибка записи каталога"
                        else:
                            expected = self.seed("1.11") if what == "newer" else self.seed(peer="5.2")
                            error = "Каталог изменился"
                        self.step(p, error)
                        self.assertEqual(self.live.read_bytes(), expected)
                        self.assertEqual(list(self.live.parent.iterdir()), [self.live])

    def test_after_winner_exits(self):
        for mode in ("app", "all"):
            self.seed()
            a, b = self.start(mode), self.start("app" if mode == "all" else "all")
            self.step(a, "locked")
            self.step(a, "replaced")
            a.stdin.write("done\n")
            a.stdin.flush()
            self.assertEqual(a.wait(timeout=10), 0)
            expected = self.live.read_bytes()
            self.step(b, "Каталог изменился")
            self.assertEqual(self.live.read_bytes(), expected)


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Assertions required")
    unittest.main()
