#!/usr/bin/env python3
"""Rename evidence files whose names other systems refuse.

Check ids such as `test:pack` end up in file names. GitHub's artifact upload and
Windows refuse names with any of " : < > | * ? \\ or a control character, and
one such file fails the whole upload. This replaces each with "-".

Usage: zeview-safe-names.py DIR
Renames files and folders below DIR, updates the evidence paths in every run.json there,
and prints one "<old>\t<new>" line per rename, relative to DIR, with control
characters escaped. Only the standard library is used.
"""

import json
import os
import re
import sys

BAD = re.compile(r'[":<>|*?\\\x00-\x1f\x7f]')


def free_name(folder, name):
    new = BAD.sub("-", name)
    stem, ext = os.path.splitext(new)
    n = 2
    while os.path.lexists(os.path.join(folder, new)):
        new = f"{stem}-{n}{ext}"
        n += 1
    return new


def fix_evidence(value, paths):
    """Update the paths in "evidence" lists; check ids elsewhere stay as they are."""
    if isinstance(value, list):
        return [fix_evidence(v, paths) for v in value]
    if isinstance(value, dict):
        return {k: [paths.get(p, p) if isinstance(p, str) else p for p in v]
                if k == "evidence" and isinstance(v, list) else fix_evidence(v, paths)
                for k, v in value.items()}
    return value


def main():
    if len(sys.argv) != 2 or not os.path.isdir(sys.argv[1]):
        print("usage: zeview-safe-names.py DIR", file=sys.stderr)
        return 1
    root = sys.argv[1]
    moved = {}  # old path -> new path, both relative to root

    def walk(folder, old_rel, new_rel):
        for name in sorted(os.listdir(folder)):
            new = name
            if BAD.search(name):
                new = free_name(folder, name)
                os.rename(os.path.join(folder, name), os.path.join(folder, new))
                print("\t".join(json.dumps(os.path.join(a, b), ensure_ascii=False)[1:-1]
                                for a, b in ((old_rel, name), (new_rel, new))))
            old, now = os.path.join(old_rel, name), os.path.join(new_rel, new)
            if old != now:
                moved[old] = now
            path = os.path.join(folder, new)
            if os.path.isdir(path) and not os.path.islink(path):
                walk(path, old, now)

    walk(root, "", "")
    if not moved:
        return 0
    back = {new: old for old, new in moved.items()}
    for folder, _, files in os.walk(root):
        if "run.json" not in files:
            continue
        # Evidence paths in run.json are relative to its own folder.
        here = os.path.relpath(folder, root)
        old_here = back.get(here, here)
        paths = {os.path.relpath(o, old_here): os.path.relpath(n, here) for o, n in moved.items()}
        path = os.path.join(folder, "run.json")
        try:
            with open(path, encoding="utf-8") as fh:
                data = json.load(fh)
        except ValueError:
            print(f"zeview-safe-names: {path} is not valid JSON; its paths were not updated", file=sys.stderr)
            continue
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(fix_evidence(data, paths), fh, indent=2, ensure_ascii=False)
            fh.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
