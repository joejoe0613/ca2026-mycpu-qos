#!/usr/bin/env bash
# Default: require a committed grid, calibration and original prediction.
# --progress: allow pending documents only before any controller RTL.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 scripts/qos/grid.py
python3 - "$@" <<'PY'
import argparse
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--progress", action="store_true")
args = parser.parse_args()


def git(*argv):
    return subprocess.check_output(["git", *argv], text=True).strip()


def fail(msg):
    sys.exit("FAIL " + msg)


def blob(rev, path):
    return git("ls-tree", rev, "--", path)


def changes(path):
    # Ignore merges inheriting a file unchanged from either parent.
    for rev in git("rev-list", "--full-history", "HEAD", "--", path).splitlines():
        parents = git("show", "-s", "--format=%P", rev).split()
        value = blob(rev, path)
        if not any(blob(parent, path) == value for parent in parents):
            if value or parents:
                yield rev, bool(value)


if git("rev-parse", "--is-shallow-repository") == "true":
    fail("full history required. Fetch the missing history first.")
git("rev-parse", "--verify", "HEAD")
pattern = ":(glob)**/QosController.scala"
controllers = set(git("log", "--full-history", "--format=%H", "HEAD", "--", pattern).split())
pending_rtl = git("status", "--porcelain", "--untracked-files=all", "--", pattern)
allow_pending = args.progress and not controllers and not pending_rtl
pending = []
for name in ("grid.json", "calibration.json", "prediction.md"):
    path = "docs/qos/" + name
    edits = list(changes(path))
    dirty = git("status", "--porcelain", "--", path)
    if not edits:
        if allow_pending:
            pending.append(name)
            continue
        fail(f"{path} must be committed before controller RTL")
    if dirty or not edits[0][1] or not blob("HEAD", path):
        fail(f"{path} missing or has pending edits")
    if name != "calibration.json" and len(edits) != 1:
        fail(f"{path} changed after its initial commit")
    rev = edits[0][0]
    if not git("show", f"{rev}:{path}").strip():
        fail(f"empty {path}")
    for rtl in controllers:
        for edit, _ in edits:
            if edit == rtl or subprocess.run(
                    ["git", "merge-base", "--is-ancestor", edit, rtl]).returncode:
                fail(f"{path} at {edit[:10]} must strictly precede controller {rtl[:10]}")
    print(f"COMMITTED {path} {rev[:12]}")
if pending:
    print("PENDING (no controller yet): " + ", ".join(pending))
elif controllers:
    print(f"PASS ancestry checked for {len(controllers)} controller history commits")
else:
    print("READY prerequisites committed. Recheck ancestry after adding QosController.scala.")
PY
