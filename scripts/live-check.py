#!/usr/bin/env python3
"""One command that says whether the deployed FairDrop is still healthy.

Checks, against the public chain (nothing is signed, nothing is spent):

  1. the engine package and the realm are both `live` (not parked, not absent);
  2. the realm answers at all (EventCount);
  3. for every draw that has a seed, `verify.py` recomputes the winners from the
     seals and secrets on chain and they match what the realm recorded;
  4. a draw that has no seed is reported as such, not treated as a failure —
     an open or cancelled draw is a valid state.

Exit code 0 means every live draw verifies; 1 means something is wrong (a
package not live, a realm that does not answer, or a draw whose result does not
follow from its inputs).

  scripts/live-check.py
  scripts/live-check.py --rpc https://rpc.onyx.testnets.gno.land:443
"""

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
REALM = "gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop"
PKG = "gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness"


def abci(rpc: str, path: str, data: str) -> str:
    body = json.dumps({
        "jsonrpc": "2.0", "id": 1, "method": "abci_query",
        "params": {"path": path, "data": base64.b64encode(data.encode()).decode()},
    }).encode()
    req = urllib.request.Request(rpc, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        res = json.loads(r.read())["result"]["response"]["ResponseBase"]
    if res.get("Error"):
        raise RuntimeError(res["Error"])
    return base64.b64decode(res["Data"]).decode() if res.get("Data") else ""


def package_status(rpc: str, path: str) -> str:
    raw = abci(rpc, "vm/qpkgmeta_json", path)
    return json.loads(raw).get("status", "?")


def event_count(rpc: str) -> int:
    txt = abci(rpc, "vm/qeval", REALM + ".EventCount()")
    m = re.search(r"\((-?\d+)\s+[A-Za-z0-9_]+\)", txt)   # "(3 int)" — never trust a digit count
    if not m:
        raise RuntimeError(f"not an integer answer: {txt.strip()[:80]}")
    return int(m.group(1))


def proof(rpc: str, event_id: int) -> dict:
    raw = abci(rpc, "vm/qeval_json", f"{REALM}.Proof({event_id})")
    typed = json.loads(raw)["results"][0]
    return json.loads(typed["V"]["value"])


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rpc", default="https://rpc.onyx.testnets.gno.land:443")
    args = ap.parse_args()
    rpc = args.rpc
    bad = 0

    print(f"FairDrop live check against {rpc}\n")

    for label, path in (("engine ", PKG), ("realm  ", REALM)):
        try:
            st = package_status(rpc, path)
        except Exception as e:                       # noqa: BLE001
            print(f"[!!] {label} {path}: {e}")
            bad += 1
            continue
        ok = st == "live"
        print(f"[{'ok' if ok else '!!'}] {label} {path}: {st}")
        if not ok:
            bad += 1

    try:
        n = event_count(rpc)
    except Exception as e:                           # noqa: BLE001
        print(f"[!!] the realm does not answer EventCount(): {e}")
        return 1
    print(f"[ok] EventCount() = {n}")

    live = open_draws = 0
    for i in range(1, n + 1):
        try:
            p = proof(rpc, i)
        except Exception as e:                       # noqa: BLE001
            print(f"[!!] draw #{i}: Proof({i}) failed: {e}")
            bad += 1
            continue
        if not p.get("seed"):
            open_draws += 1
            print(f"[..] draw #{i}: no seed yet ({len(p['entrants'])} tickets, "
                  f"{sum(1 for t in p['entrants'] if t['secret'])} revealed)")
            continue
        live += 1
        res = subprocess.run(
            [sys.executable, os.path.join(HERE, "verify.py"), "--rpc", rpc, "--id", str(i)],
            capture_output=True, text=True,
        )
        if res.returncode == 0:
            print(f"[ok] draw #{i}: verified — {sum(1 for t in p['entrants'] if t['rank'])} winner(s)")
        else:
            print(f"[!!] draw #{i}: verification FAILED\n{res.stdout}{res.stderr}")
            bad += 1

    print(f"\n{live} drawn, {open_draws} without a seed, {bad} problem(s)")
    if bad:
        print("NOT OK")
        return 1
    print("OK — every package is live and every drawn result recomputes from chain state.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
