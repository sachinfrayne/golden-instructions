#!/usr/bin/env python3
"""Use secrets from a .env file in an API call without ever printing them.

    python3 -I use_secret.py          basic auth with USERNAME and PASSWORD
    python3 -I use_secret.py bearer   "Authorization: Bearer" header with API_TOKEN

Overrides: ENV_FILE (default: ../.env), API_URL (default: a fake .invalid
address that never resolves, so nothing leaves the machine).

Standard library only. The interesting part is not the parsing, it is the
places Python leaks secrets by default. Each one is marked LEAK TRAP below.
"""

import base64
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ENV_FILE = Path(os.environ.get("ENV_FILE", Path(__file__).resolve().parent.parent / ".env"))
API_URL = os.environ.get("API_URL", "https://api.example.invalid/login")
KEY_RE = re.compile(r"^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=(.*)$")


def read_env(path: Path, wanted: set[str]) -> dict[str, str]:
    """Return only the wanted keys. Never return or print the whole file.

    Deliberately not os.environ: values that never enter the process
    environment can't leak to child processes or `ps eww`.
    """
    found: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():  # splitlines drops \r too
        m = KEY_RE.match(line)
        if not m or m.group(1) not in wanted or m.group(1) in found:
            continue
        value = m.group(2).strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        found[m.group(1)] = value
    return found


def key_names(path: Path) -> list[str]:
    return [m.group(1) for line in path.read_text(encoding="utf-8").splitlines() if (m := KEY_RE.match(line))]


def main() -> int:
    mode = sys.argv[1] if len(sys.argv) > 1 else "basic"
    if not ENV_FILE.is_file():
        print(f"No .env at {ENV_FILE}. Copy .env.example to .env and fill it in.", file=sys.stderr)
        return 1
    print("Keys found in .env:", " ".join(key_names(ENV_FILE)) or "(none)")

    if mode == "basic":
        needed = {"USERNAME", "PASSWORD"}
        used = "basic auth from USERNAME, PASSWORD"
    elif mode == "bearer":
        needed = {"API_TOKEN"}
        used = "bearer token from API_TOKEN"
    else:
        print(f"Usage: {sys.argv[0]} [basic|bearer]", file=sys.stderr)
        return 2

    secrets = read_env(ENV_FILE, needed)
    missing = sorted(k for k in needed if not secrets.get(k))
    if missing:
        # Name the keys, never the dict. LEAK TRAP: print(secrets) or an
        # f-string like f"{secrets=}" would print every value.
        print("Missing or empty in .env:", ", ".join(missing), file=sys.stderr)
        return 1

    if mode == "basic":
        pair = f"{secrets['USERNAME']}:{secrets['PASSWORD']}".encode()
        auth = "Basic " + base64.b64encode(pair).decode()
    else:
        auth = "Bearer " + secrets["API_TOKEN"]

    # LEAK TRAP: never put credentials in the URL (https://user:pass@host or
    # ?token=...). URLs end up in exception messages, logs and proxies.
    req = urllib.request.Request(API_URL, headers={"Authorization": auth})

    # LEAK TRAP: http.client.HTTPConnection.debuglevel = 1, requests/urllib3
    # DEBUG logging, and NODE_DEBUG=http in Node all print request headers,
    # including Authorization. Leave them off when secrets are in play.
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            result = str(resp.status)
    except urllib.error.HTTPError as e:
        result = str(e.code)
    except Exception as e:  # noqa: BLE001
        # LEAK TRAP: don't print the exception or traceback blindly. Some
        # libraries put headers or the request in the message, and tools like
        # pytest -l, rich or better_exceptions print local variables.
        result = f"no response ({type(e).__name__})"

    print(f"Called {API_URL} with {used}. Result: {result}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
