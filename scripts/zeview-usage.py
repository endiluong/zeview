#!/usr/bin/env python3
"""Sum the tokens and wall time a Claude Code session has used.

Usage:
  zeview-usage.py --session SESSION_ID [--since ISO8601]

Reads only this session's own transcript files:
  <config>/projects/*/<SESSION_ID>.jsonl
  <config>/projects/*/<SESSION_ID>/subagents/*.jsonl
where <config> is $CLAUDE_CONFIG_DIR or ~/.claude. It never globs other
sessions. Prints one JSON object. If the transcript can't be found, prints
{"available": false, ...} so the evidence pack can say "not measured" rather
than guess.
"""

import argparse
import datetime as dt
import glob
import json
import os
import sys


def parse_ts(value):
    if not value:
        return None
    try:
        return dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


def files_for(config, session):
    main = glob.glob(os.path.join(config, "projects", "*", f"{session}.jsonl"))
    subs = glob.glob(os.path.join(config, "projects", "*", session, "subagents", "*.jsonl"))
    return main, subs


def scan(path, since, seen, totals, times):
    with open(path, encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            try:
                entry = json.loads(raw)
            except json.JSONDecodeError:
                continue
            ts = parse_ts(entry.get("timestamp"))
            if since and ts and ts < since:
                continue
            if ts:
                times.append(ts)
            msg = entry.get("message")
            if not isinstance(msg, dict):
                continue
            usage = msg.get("usage")
            if not isinstance(usage, dict):
                continue
            # A streamed message is written as several entries that repeat
            # its usage; count each message id once, keeping the largest.
            key = (path, msg.get("id") or entry.get("uuid"))
            prev = seen.get(key)
            cur = {
                "input": usage.get("input_tokens", 0) or 0,
                "output": usage.get("output_tokens", 0) or 0,
                "cache_read": usage.get("cache_read_input_tokens", 0) or 0,
                "cache_creation": usage.get("cache_creation_input_tokens", 0) or 0,
            }
            if prev:
                for k in cur:
                    totals[k] -= prev[k]
                cur = {k: max(cur[k], prev[k]) for k in cur}
            for k in cur:
                totals[k] += cur[k]
            seen[key] = cur


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--session", required=True)
    p.add_argument("--since", help="only count entries at or after this ISO8601 time")
    a = p.parse_args()

    config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    since = parse_ts(a.since)
    if a.since and since is None:
        raise SystemExit(f"--since is not ISO8601: {a.since}")
    if since and since.tzinfo is None:
        since = since.replace(tzinfo=dt.timezone.utc)

    main_files, sub_files = files_for(config, a.session)
    if not main_files:
        print(json.dumps({"available": False, "session": a.session,
                          "reason": "transcript not found"}))
        return 0

    totals = {"input": 0, "output": 0, "cache_read": 0, "cache_creation": 0}
    seen, times = {}, []
    for path in main_files + sub_files:
        scan(path, since, seen, totals, times)

    start = since or (min(times) if times else None)
    end = max(times) if times else None
    minutes = round((end - start).total_seconds() / 60, 1) if start and end else None
    out = {
        "available": True,
        "session": a.session,
        "since": a.since,
        "tokens": dict(totals, total=sum(totals.values())),
        "subagent_transcripts": len(sub_files),
        "minutes": minutes,
    }
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
