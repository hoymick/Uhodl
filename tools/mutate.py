#!/usr/bin/env python3
"""Mutation testing for Uhodl: plants each bug in tools/mutants.py on its own
in a temporary copy of the repo, runs the full test suite, and reports which
bugs the tests catch. Needs `gno` on PATH (or GNO=/path/to/gno).

    python3 tools/mutate.py
"""
import os, shutil, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
repo = os.path.dirname(here)
sys.path.insert(0, here)
from mutants import M

gno = os.environ.get("GNO", "gno")
caught = 0
for i, (f, old, new, why) in enumerate(M, 1):
    tmp = tempfile.mkdtemp()
    shutil.copytree(repo, tmp + "/u", ignore=shutil.ignore_patterns(".git", "site", "docs"))
    path = tmp + "/u/realm/" + f
    src = open(path).read()
    if src.count(old) != 1:
        print(f"{i:2} BAD MUTANT ({why})")
        continue
    open(path, "w").write(src.replace(old, new))
    r = subprocess.run([gno, "test", "./realm", "./giftjar", "./examples/den", "./examples/poll"],
                       cwd=tmp + "/u", capture_output=True, text=True)
    hit = r.returncode != 0
    caught += hit
    print(f"{i:2} {'caught  ' if hit else 'MISSED  '} {why}", flush=True)
    shutil.rmtree(tmp)
print(f"\n{caught}/{len(M)} planted bugs caught")
sys.exit(0 if caught == len(M) else 1)
