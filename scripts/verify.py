#!/usr/bin/env python3
"""Recompute a FairDrop draw from chain state and check what the realm recorded.

This is the "don't trust the board" tool: it re-implements the sealing, seed
fold and weighted draw in ~100 lines of Python, reads the draw's inputs with
one chain query, and reports whether the recorded seed and winners follow from
them. If it says OK, the result is a consequence of the seals and secrets that
were committed before entries closed.

Usage:
  scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 \
                    --realm gno.land/r/<addr>/fairdrop --id 1
  scripts/verify.py --proof proof.json     # offline, from a saved Proof() blob
  scripts/verify.py --file proof.json      # same, alias

Exit code 0 means every check passed, 1 means a mismatch.
"""

import argparse
import base64
import hashlib
import json
import sys
import urllib.request

SEAL_DOMAIN = "fairdrop/seal/v1"
SEED_DOMAIN = "fairdrop/seed/v1"
MAX_U64 = 2**64 - 1


# --------------------------------------------------------------------- chain

def rpc_qeval(rpc_url: str, realm: str, expr: str) -> str:
    """Run `<realm>.<expr>` through the chain's vm/qeval_json query."""
    expr_text = f"{realm}.{expr}"
    payload = json.dumps({
        "jsonrpc": "2.0",
        "id": "verify",
        "method": "abci_query",
        # JSON-RPC carries bytes as base64; the GET form of the same query
        # would take 0x-prefixed hex.
        "params": {"path": "vm/qeval_json", "data": base64.b64encode(expr_text.encode()).decode()},
    }).encode()
    req = urllib.request.Request(rpc_url, data=payload, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        body = json.load(resp)
    result = body.get("result", {}).get("response", {}).get("ResponseBase", {})
    if result.get("Error"):
        raise SystemExit(f"chain query failed: {result['Error']}")
    if not result.get("Data"):
        raise SystemExit(f"chain returned nothing for {expr_text!r}")
    raw = base64.b64decode(result["Data"]).decode()
    try:
        typed = json.loads(raw)
        return typed["results"][0]["V"]["value"]
    except (json.JSONDecodeError, KeyError, IndexError):
        # Older chains answer vm/qeval with Go-style text like ("..." string).
        text = raw.strip()
        start, end = text.find('"'), text.rfind('"')
        if start != -1 and end > start:
            return json.loads(text[start:end + 1])
        return text


def fetch_proof(rpc_url: str, realm: str, event_id: int) -> dict:
    if rpc_url.endswith("/status"):
        rpc_url = rpc_url[: -len("/status")]
    raw = rpc_qeval(rpc_url, realm, f"Proof({event_id})")
    try:
        return json.loads(raw)
    except json.JSONDecodeError as exc:
        raise SystemExit(f"could not parse the Proof() payload: {exc}\n{raw[:400]}")


# ----------------------------------------------------------------- algorithm

def seal_of(domain: str, address: str, weight: int, secret: str) -> str:
    payload = f"{SEAL_DOMAIN}|{domain}|{address}|{weight}|{secret}"
    return hashlib.sha256(payload.encode()).hexdigest()


def seed_of(domain: str, chain_id: str, event_id: int, leaves: list[str]) -> str:
    payload = f"{SEED_DOMAIN}|{domain}|{chain_id}|{event_id}|" + "".join(l + "|" for l in leaves)
    return hashlib.sha256(payload.encode()).hexdigest()


class Stream:
    """SHA-256 in counter mode, exactly as gno.land/p/fairdrop/fairness reads it."""

    def __init__(self, seed: str):
        self.seed = seed
        self.counter = 0
        self.buf = b""
        self.pos = 0

    def uint64(self) -> int:
        if self.pos + 8 > len(self.buf):
            self.buf = hashlib.sha256(f"{self.seed}|{self.counter}".encode()).digest()
            self.counter += 1
            self.pos = 0
        v = int.from_bytes(self.buf[self.pos:self.pos + 8], "big")
        self.pos += 8
        return v

    def below(self, n: int) -> int:
        limit = (MAX_U64 // n) * n
        while True:
            v = self.uint64()
            if v < limit:
                return v % n


def draw(seed: str, tickets: list[dict], k: int) -> list[str]:
    pool = list(tickets)
    stream = Stream(seed)
    winners = []
    while len(winners) < k and pool:
        total = sum(t["weight"] for t in pool)
        if total == 0:
            break
        pick = stream.below(total)
        acc, at = 0, None
        for i, t in enumerate(pool):
            if t["weight"] == 0:
                continue
            acc += t["weight"]
            if pick < acc:
                at = i
                break
        winners.append(pool[at]["address"])
        pool.pop(at)
    return winners


# ---------------------------------------------------------------------- main

def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--rpc", help="chain RPC endpoint, e.g. https://rpc.onyx.testnets.gno.land:443")
    ap.add_argument("--realm", default="gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop")
    ap.add_argument("--id", type=int, default=1, help="draw id")
    ap.add_argument("--proof", "--file", dest="proof", help="read a saved Proof() JSON instead of querying")
    args = ap.parse_args()

    if args.proof:
        proof = json.load(open(args.proof))
    elif args.rpc:
        proof = fetch_proof(args.rpc, args.realm, args.id)
    else:
        ap.error("give --rpc or --proof")

    domain = proof["domain"]
    chain_id = proof["chain_id"]
    event_id = proof["event"]
    entrants = proof["entrants"]
    recorded_seed = proof["seed"]
    print(f"draw #{event_id} on {chain_id} · domain {domain}")
    print(f"entrants: {len(entrants)} sealed, ", end="")
    revealed = [e for e in entrants if e["secret"]]
    print(f"{len(revealed)} revealed, {proof['slots']} winner slot(s)\n")

    failures = []

    # 1. every revealed secret must open its own seal
    for e in revealed:
        want = seal_of(domain, e["address"], e["weight"], e["secret"])
        if want != e["seal"]:
            failures.append(f"seal mismatch for {e['address']}: chain says {e['seal']}, the secret opens {want}")
    print(f"[{'ok' if not failures else 'FAIL'}] seals re-hash from the revealed secrets")

    # 2. roster order must be the canonical one the fold assumes
    addresses = [e["address"] for e in entrants]
    if addresses != sorted(addresses):
        failures.append("roster is not in ascending address order; the fold is not reproducible")
    print(f"[{'ok' if addresses == sorted(addresses) else 'FAIL'}] roster is in canonical (ascending address) order")

    # 3. seed fold
    leaves = [f"{e['seal']}:{e['secret']}" for e in revealed]
    computed_seed = seed_of(domain, chain_id, event_id, leaves)
    if not recorded_seed:
        print("[--] draw has no seed recorded (not drawn yet)")
        return 1
    if computed_seed != recorded_seed:
        failures.append(f"seed mismatch: chain says {recorded_seed}, the leaves fold to {computed_seed}")
    print(f"[{'ok' if computed_seed == recorded_seed else 'FAIL'}] seed = {computed_seed}")

    # 4. weighted draw over the revealed roster
    winners = draw(recorded_seed, [{"address": e["address"], "weight": e["weight"]} for e in revealed],
                   proof["slots"])
    recorded = [(e["rank"], e["address"]) for e in entrants if e.get("rank")]
    recorded.sort()
    if [a for _, a in recorded] != winners:
        failures.append(f"winner mismatch: chain says {[a for _, a in recorded]}, the draw gives {winners}")
    print(f"[{'ok' if [a for _, a in recorded] == winners else 'FAIL'}] winners recomputed from the seed")

    print()
    for rank, addr in recorded:
        weight = next(e["weight"] for e in entrants if e["address"] == addr)
        print(f"  #{rank}  {addr}  (weight {weight})")
    print()

    if failures:
        for f in failures:
            print("FAIL:", f)
        return 1
    print("OK — the recorded result follows from the seals, the revealed secrets and the weights on chain.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
