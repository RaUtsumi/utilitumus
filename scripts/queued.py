#!/usr/bin/env python3
"""Run one local build or check at a time across Utilitumus worktrees."""
import fcntl
import os
from pathlib import Path
import sys
import time

if len(sys.argv) < 2:
    sys.exit("Usage: scripts/queued.py command [args...]")

folder = Path.home() / "Library/Caches/UtilitumusBuilds"
folder.mkdir(mode=0o700, parents=True, exist_ok=True)
fd = os.open(folder / "heavy.lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
start = time.monotonic()
fcntl.flock(fd, fcntl.LOCK_EX)
print(f"Waited {time.monotonic() - start:.1f}s for the build slot", file=sys.stderr)
# Keep the lock for the lifetime of the command. An interrupted parent
# must not admit a second build while its compilers are still running.
os.set_inheritable(fd, True)
os.environ.setdefault("UTILITUMUS_SWIFT_JOBS", "2")
if Path(sys.argv[1]).name == "release-all.sh":
    os.environ.setdefault("RELEASE_ALL_JOBS", "1")
os.execvp(sys.argv[1], sys.argv[1:])
