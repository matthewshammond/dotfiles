#!/usr/bin/env python3
"""Keep the 1Password SSH agent forwarded to every Rex session on chosen hosts.

Rex host sessions are reached over Tailscale, not ssh, so ssh's ForwardAgent
never applies to them. `rex forward ssh-agent` is Rex's equivalent of ssh -A,
but it covers one session and must be running. This daemon polls each host and
starts a forward for any session that lacks one, so a session opened from the
Rex app gets the agent within a couple of seconds. git and pam_ssh_agent_auth
sudo on the host then ask 1Password (Touch ID) on this Mac.

Hosts come from the arguments, or one label per line in
~/.config/rex-agent-forward/hosts. Run by launchd: plist/local.rex-agent-forward.plist
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

REX = os.environ.get("REX_BIN", "/opt/homebrew/bin/rex")
AGENT = Path.home() / "Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
HOSTS_FILE = Path.home() / ".config/rex-agent-forward/hosts"
POLL = 2.0
TIMEOUT = 10


def log(msg: str) -> None:
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


def rex_json(host: str, *args: str) -> dict | None:
    try:
        out = subprocess.run(
            [REX, "-S", host, *args, "--json"],
            capture_output=True, text=True, timeout=TIMEOUT,
        )
    except subprocess.TimeoutExpired:
        return None
    if out.returncode != 0:
        return None
    try:
        return json.loads(out.stdout)
    except json.JSONDecodeError:
        return None


def load_hosts() -> list[str]:
    if len(sys.argv) > 1:
        return sys.argv[1:]
    if HOSTS_FILE.exists():
        return [l.strip() for l in HOSTS_FILE.read_text().splitlines()
                if l.strip() and not l.lstrip().startswith("#")]
    sys.exit(f"no hosts: pass labels or list them in {HOSTS_FILE}")


def main() -> None:
    hosts = load_hosts()
    procs: dict[tuple[str, str], subprocess.Popen] = {}
    down: dict[str, float] = {}
    log(f"forwarding {AGENT} to Rex sessions on: {', '.join(hosts)}")

    while True:
        for key, p in list(procs.items()):
            if p.poll() is not None:
                del procs[key]

        for host in hosts:
            if down.get(host, 0) > time.monotonic():
                continue
            sessions = rex_json(host, "session", "ls")
            if sessions is None:
                down[host] = time.monotonic() + 30
                continue
            forwards = rex_json(host, "forward", "ls") or {}
            ours = {f["session_id"] for f in forwards.get("forwards", [])
                    if f.get("connect") == str(AGENT) and f.get("state") == "active"}

            for s in sessions.get("sessions", []):
                sid = s["session_id"]
                key = (host, sid)
                if key in procs or sid in ours:
                    continue
                log(f"{host}: forwarding agent to session {s.get('label') or sid}")
                procs[key] = subprocess.Popen(
                    [REX, "-S", host, "forward", "ssh-agent",
                     "--agent", str(AGENT), "--session", sid],
                    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                )
        time.sleep(POLL)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
