#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B - <<'PY'
import runpy
import tempfile
from pathlib import Path

render = runpy.run_path("scripts/changeset.py")["render"]
render(Path.cwd())
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    (root / "Catalog").mkdir()
    (root / "Catalog/catalog.json").write_text('{"apps":[{"id":"voice"}]}')
    changes = root / ".changeset"
    changes.mkdir()
    (changes / "hub.new.md").write_text("- Hub only.\n")
    (changes / "voice.model.md").write_text("- Voice only.\n")
    assert render(root, "voice") == "- Voice only."
    assert render(root, "hub") == "- Hub only."
    assert render(root) == "## hub\n\n- Hub only.\n\n## voice\n\n- Voice only."
    for name, text, target in [
        ("site.news.md", "- Website.", "not-an-app"),
        ("typo.new.md", "- Typo.", None),
        ("hub.new2.md", "- Русский", None),
        ("hub.new2.md", "", None),
        ("hub.new2.md", "No bullet", None),
        ("hub.new2.md", "-   ", None),
        ("hub.new2.md", "- Valid.", "site"),
    ]:
        path = changes / name
        path.write_text(text)
        try:
            render(root, target)
        except ValueError:
            pass
        else:
            raise AssertionError((name, text, target))
        path.unlink()
print("Changeset grouping, filtering and validation OK")
PY
