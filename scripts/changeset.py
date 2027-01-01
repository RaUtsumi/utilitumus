"""Preview pending English changesets without touching Git or publishing."""
import argparse
import json
import re
from pathlib import Path


def render(root, component=None):
    catalog = json.loads((root / "Catalog/catalog.json").read_text(encoding="utf-8"))
    known = {"hub", "site"} | {app["id"] for app in catalog["apps"]}
    if component is not None and component not in known:
        raise ValueError(f"Unknown component: {component}")
    groups = {}
    for path in sorted((root / ".changeset").glob("*.md")):
        if path.name == "README.md":
            continue
        name, _, slug = path.stem.partition(".")
        if name not in known or not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", slug):
            raise ValueError(f"Invalid changeset filename: {path.name}")
        lines = path.read_text(encoding="utf-8").splitlines()
        if not lines or any(not line.startswith("- ") or not line[2:].strip()
                            or re.search("[А-Яа-яЁё]", line) for line in lines):
            raise ValueError(f"Expected English bullets in {path.name}")
        groups.setdefault(name, []).extend(lines)
    if component is not None:
        if component not in groups:
            raise ValueError(f"No pending changes for {component}")
        return "\n".join(groups[component])
    return "\n\n".join(f"## {key}\n\n" + "\n".join(lines) for key, lines in groups.items())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("component", nargs="?")
    args = parser.parse_args()
    try:
        print(render(Path(__file__).resolve().parents[1], args.component))
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
