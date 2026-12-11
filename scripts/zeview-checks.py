#!/usr/bin/env python3
"""Track flaky checks for one project.

Rules (from the Zeview design):
  - A failing check gets one retry. Fail then pass is a "flaky" result.
  - A check that is flaky on 2 different runs is quarantined: it still runs,
    but it no longer blocks a merge, and the evidence pack lists it.
  - A quarantined check is restored after 10 clean passes in a row.

Usage:
  zeview-checks.py --state DIR record CHECK RESULT --run RUN_ID
      RESULT is pass | fail | flaky. Prints the check's status line.
  zeview-checks.py --state DIR status CHECK
  zeview-checks.py --state DIR list [--quarantined]

State lives in DIR/checks.json. Only the standard library is used.
"""

import argparse
import datetime as dt
import fcntl
import json
import os
import sys
import tempfile

QUARANTINE_AFTER = 2
RESTORE_AFTER = 10
HISTORY = 30


def load(path):
    if not os.path.exists(path):
        return {"schema": 1, "checks": {}}
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2, sort_keys=True)
        fh.write("\n")
    os.replace(tmp, path)


def blank():
    return {
        "status": "active",
        "flaky_runs": [],
        "clean_streak": 0,
        "history": [],
    }


def line(name, c):
    blocking = "blocking" if c["status"] == "active" else "non-blocking"
    return (
        f"{name}\tstatus={c['status']}\t{blocking}"
        f"\tflaky_runs={len(c['flaky_runs'])}\tclean_streak={c['clean_streak']}"
    )


def record(data, name, result, run_id):
    c = data["checks"].setdefault(name, blank())
    event = None
    c["history"] = (c["history"] + [{"run": run_id, "result": result,
                                     "at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")}])[-HISTORY:]
    if result == "flaky":
        if run_id not in c["flaky_runs"]:
            c["flaky_runs"].append(run_id)
        c["clean_streak"] = 0
        if c["status"] == "active" and len(c["flaky_runs"]) >= QUARANTINE_AFTER:
            c["status"] = "quarantined"
            event = "QUARANTINED"
    elif result == "pass":
        c["clean_streak"] += 1
        if c["status"] == "quarantined" and c["clean_streak"] >= RESTORE_AFTER:
            c["status"] = "active"
            c["flaky_runs"] = []
            event = "RESTORED"
    elif result == "fail":
        c["clean_streak"] = 0
    else:
        raise SystemExit(f"unknown result {result!r}: use pass, fail or flaky")
    return c, event


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--state", required=True, help="state directory from zeview-locate.sh")
    sub = p.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("record")
    r.add_argument("check")
    r.add_argument("result", choices=["pass", "fail", "flaky"])
    r.add_argument("--run", required=True)
    s = sub.add_parser("status")
    s.add_argument("check")
    ls = sub.add_parser("list")
    ls.add_argument("--quarantined", action="store_true")
    a = p.parse_args()

    path = os.path.join(a.state, "checks.json")
    os.makedirs(a.state, exist_ok=True)
    # Reviewers can record at the same time; hold a lock across
    # read-change-write so no result is lost.
    with open(os.path.join(a.state, "checks.lock"), "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        data = load(path)
        if a.cmd == "record":
            c, event = record(data, a.check, a.result, a.run)
            save(path, data)
    if a.cmd == "record":
        print(line(a.check, c) + (f"\t{event}" if event else ""))
    elif a.cmd == "status":
        print(line(a.check, data["checks"].get(a.check, blank())))
    else:
        for name in sorted(data["checks"]):
            c = data["checks"][name]
            if a.quarantined and c["status"] != "quarantined":
                continue
            print(line(name, c))
    return 0


if __name__ == "__main__":
    sys.exit(main())
