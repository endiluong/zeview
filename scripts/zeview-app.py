#!/usr/bin/env python3
"""Start and stop one isolated app instance for a verify run.

Each run gets its own free port and its own data folder, so a writer and a
fresh reviewer can drive the app side by side without killing each other's
server or wiping each other's data. Stop only ever signals the process group
this script started.

Usage:
  zeview-app.py start --run-dir DIR [--base-port 3300] [--data-dir DIR]
                      [--health URL] [--timeout 90] -- COMMAND [ARGS...]
  zeview-app.py stop --run-dir DIR
  zeview-app.py status --run-dir DIR

start picks the first free port at or above --base-port and runs COMMAND
from the current folder in a new process group, with these variables set:
  PORT, ZEVIEW_PORT       the chosen port
  ZEVIEW_DATA_DIR         a fresh data folder: --data-dir, default
                          <run-dir>/data. Pass a folder under work_dir
                          when the app serves files from its data folder,
                          since ~/.zeview has a dot segment.
"{port}" and "{data_dir}" in COMMAND or --health are replaced too.
It waits until --health answers with HTTP 2xx/3xx (or the port accepts a
connection when --health is not given), then prints key=value lines:
port, pid, data_dir, log. Output goes to <run-dir>/app.log.
"""

import argparse
import os
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request


def port_free(port):
    for host in ("127.0.0.1", "0.0.0.0"):
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:
                s.bind((host, port))
            except OSError:
                return False
    return True


def free_port(base, tries=200):
    for port in range(base, base + tries):
        if port_free(port):
            return port
    raise SystemExit(f"no free port in {base}-{base + tries - 1}")


def answers(port, health):
    if health:
        try:
            with urllib.request.urlopen(health, timeout=2) as r:
                return 200 <= r.status < 400
        except urllib.error.HTTPError as e:
            return 200 <= e.code < 400
        except (urllib.error.URLError, OSError, ValueError):
            return False
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.settimeout(1)
        return s.connect_ex(("127.0.0.1", port)) == 0


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def read(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read().strip()
    except FileNotFoundError:
        return None


def start(a):
    if not a.command:
        raise SystemExit("start needs a command after --")
    run_dir = os.path.abspath(a.run_dir)
    os.makedirs(run_dir, exist_ok=True)
    pid_file = os.path.join(run_dir, "app.pid")
    old = read(pid_file)
    if old and alive(int(old)):
        raise SystemExit(f"an instance from this run is already up (pid {old}); stop it first")

    port = free_port(a.base_port)
    data_dir = os.path.abspath(a.data_dir or os.path.join(run_dir, "data"))
    os.makedirs(data_dir, exist_ok=True)
    fill = lambda v: v.replace("{port}", str(port)).replace("{data_dir}", data_dir)
    command = [fill(c) for c in a.command]
    health = fill(a.health) if a.health else None

    env = dict(os.environ, PORT=str(port), ZEVIEW_PORT=str(port), ZEVIEW_DATA_DIR=data_dir)
    log_path = os.path.join(run_dir, "app.log")
    log = open(log_path, "ab")
    proc = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                            env=env, start_new_session=True)
    with open(pid_file, "w", encoding="utf-8") as fh:
        fh.write(str(proc.pid))
    with open(os.path.join(run_dir, "app.port"), "w", encoding="utf-8") as fh:
        fh.write(str(port))

    deadline = time.time() + a.timeout
    while time.time() < deadline:
        if proc.poll() is not None:
            raise SystemExit(f"app exited with code {proc.returncode} before it was ready; see {log_path}")
        if answers(port, health):
            print(f"port={port}\npid={proc.pid}\ndata_dir={data_dir}\nlog={log_path}")
            return 0
        time.sleep(0.5)
    stop_pid(proc.pid)
    raise SystemExit(f"app not ready after {a.timeout}s on port {port}; stopped it; see {log_path}")


def stop_pid(pid, grace=10):
    try:
        os.killpg(pid, signal.SIGTERM)
    except ProcessLookupError:
        return
    end = time.time() + grace
    while time.time() < end:
        try:
            os.killpg(pid, 0)
        except ProcessLookupError:
            return
        time.sleep(0.2)
    try:
        os.killpg(pid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def stop(a):
    pid_file = os.path.join(a.run_dir, "app.pid")
    pid = read(pid_file)
    if not pid:
        print("stopped=none")
        return 0
    stop_pid(int(pid))
    os.remove(pid_file)
    print(f"stopped={pid}")
    return 0


def status(a):
    pid = read(os.path.join(a.run_dir, "app.pid"))
    port = read(os.path.join(a.run_dir, "app.port"))
    up = bool(pid) and alive(int(pid))
    print(f"running={'yes' if up else 'no'}\npid={pid or ''}\nport={port or ''}")
    return 0


def main():
    argv = sys.argv[1:]
    command = []
    if "--" in argv:
        i = argv.index("--")
        argv, command = argv[:i], argv[i + 1:]
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("start")
    s.add_argument("--run-dir", required=True)
    s.add_argument("--base-port", type=int, default=3300)
    s.add_argument("--data-dir")
    s.add_argument("--health")
    s.add_argument("--timeout", type=float, default=90)
    for name in ("stop", "status"):
        sub.add_parser(name).add_argument("--run-dir", required=True)
    a = p.parse_args(argv)
    a.command = command
    return {"start": start, "stop": stop, "status": status}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main())
