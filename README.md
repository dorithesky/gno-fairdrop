# FairDrop

**Raffles whose result anyone can check — a commit–reveal draw board for gno.land, plus the reusable fairness engine behind it.**

Organizers open a draw; entrants seal a ticket by publishing only a hash of a locally generated secret; when entries close they reveal the secret; anyone can then press the draw, and the winners come from a seed folded out of the revealed secrets in address order. Every result is recomputable from public on-chain data, and the realm ships the inputs on the page that show it.

```
packages   gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness   (reusable engine)
realm      gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop   (the board)
testnet    onyx-1
```

**Demo (1m44s, 1280×720):** <https://cdn.jsdelivr.net/gh/dorithesky/gno-fairdrop@main/demo.mp4>
— the recorded Onyx run on screen, then `scripts/verify.py` recomputing the same winners from chain state. The file is committed at the repository root (`demo.mp4`, 3.2 MB), so it streams straight from the CDN.

**Live board (no install, no build step):** <https://dorithesky.github.io/gno-fairdrop/>
— reads a draw from the realm over one public RPC call and re-hashes every seal and
the seed **in the browser**, with a green or red line per check. It also makes a
seal for a ticket you want to enter.

**Judge's path, in five minutes:** [JUDGES.md](JUDGES.md) · **threat model:** [SECURITY.md](SECURITY.md)

---

## 1. What is deployed

| item | path | transaction |
|---|---|---|
| engine | `gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness` | `569e8357461bdf0c93df2ba66657a7a5a32c5db9ef0db3d160b9da093e5e4420` (height 1375256) |
| realm | `gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop` | `a43cb245c92714ad7d30a2eed0ea5d75e75f58073ff5bcc6f9320029c710ff8d` (height 1375265) |

gnoweb:
<https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop>

**Current chain state: both packages are `live`** (an approver enabled them on 2026-11-25) and three draws have run on the testnet — see `docs/onyx-demo.md` for the first
run and `docs/onyx-draw3.md` for a selective one (four tickets, one forfeit, one 3×
weighted ticket, one winner). Before that, both had been parked: Onyx runs `vm:p:code_submission_policy = inert`, so a deploy is accepted, stored and paid for, but it is not type-checked, executed or callable until an address on the chain's `vm:p:pkg_approvers` list sends `MsgEnablePackage`. That queue held well over 130 packages when this was written, and those seven approver accounts are hand-operated.

What to do if a redeploy is ever parked the same way (a person has to do this part):

- ask in the Gno.land Discord, channel `#gnome-tavern-hackathon`, with the two tx hashes above;
- or, if you hold an approver key, approval is the `MsgEnablePackage` transaction (`gnokey maketx enablepkg`), signed by that approver — gnomcp has no tool for it, so it is a gnokey step by the key holder;
- until then, everything below runs unchanged on a local chain: `scripts/demo-local.sh` executes the entire lifecycle with real transactions in about two minutes (§5).

One caveat if you ask an approver for the enable: approval names the **hash of the exact source** being approved (`gnokey maketx enablepkg -pkgdir …`), so do not redeploy to the same path after making the request — that would replace the parked bytes and invalidate the approval.

Why this namespace: gno.land only lets an account deploy under its own address namespace or under a name it has registered in `r/sys/users` (the name registry only issues `nym-…###` pseudonyms). `gno.land/p/fairdrop/...` is therefore refused with `unauthorized user`; the address namespace is the standard, registration-free path.

## 2. How a draw works

```
entrant (off chain)                      the chain
───────────────────                      ─────────
secret  = random 32 bytes
seal    = sha256("fairdrop/seal/v1|realm#id|addr|weight|secret")
              └─────────────── Register(id, seal, weight) ──────────►  roster += {addr, weight, seal}
                                                                      (one ticket per address)

   … entries close at closesAt (block time) …

              └─────────────── Reveal(id, secret) ─────────────────►  seal == sha256(...) ? keep secret
                                                                      else reject; no reveal = forfeit

   … reveal window ends at revealEndsAt …

anyone, or a passer-by:
              └─────────────── Draw(id) ───────────────────────────►  seed = fold(revealed leaves, address order)
                                                                      winners = weighted draw(seed, k)
                                                                      every input stays on chain
```

| phase | who acts | what the chain fixes |
|---|---|---|
| **open** | organizer `Create(...)`, entrants `Register(...)` | each ticket = `sha256("fairdrop/seal/v1\|<realm>#<id>\|<entrant>\|<weight>\|<secret>")`; the roster, the weights and the deadline are set in stone |
| **closed** (block time reaches `closesAt`) | nobody | the roster is frozen; no entry can be added, dropped or re-weighted |
| **reveal** | entrants `Reveal(secret)` | the realm re-hashes the secret against the seal it already holds; a secret that does not open its own seal is rejected, and so is a ticket that never reveals (forfeit) |
| **drawable** (block time reaches `revealEndsAt`) | **anyone** `Draw(...)` | seed = `sha256("fairdrop/seed/v1\|<realm>#<id>\|<chain>#<id>\|<seal>:<secret>\|…")` over the revealed tickets in ascending address order; winners = a weighted sample without replacement taken from that seed |

The realm never holds money and never needs randomness from the chain: the draw is a pure function of data that was committed *before* anybody could know the others' secrets.

### Why the result cannot be steered

- **The organizer cannot see the entries.** Until the reveal window, the chain holds only digests.
- **The organizer cannot close early, add, drop or re-weight.** Deadlines are block time; weight is inside the digest the entrant signed before the deadline; `Register` refuses a second ticket per address.
- **An entrant cannot change their value after seeing others.** A reveal is accepted only if it re-hashes to the seal already stored, and only during the reveal window.
- **A seed cannot be lifted to another event or chain.** The event id, the realm path and the chain id are inside both the seal and the fold.
- **Nobody has to trust the page.** `scripts/verify.py` reads the draw's inputs with one chain query and recomputes the seed and the winners in Python (§6).

### Limits, stated honestly

- **Withholding.** An entrant who seals and never reveals forfeits — but deciding *whether* to reveal changes which leaves the seed folds over, so a withholder can shift the outcome away from the seed they would otherwise have produced. They cannot promote anyone (their own ticket is gone and a revealed secret cannot be rewritten), and the UI marks them `forfeited`. A production draw can add a small bond that a missed reveal burns; the engine leaves that to the realm that uses it.
- **One ticket per address, not per person.** Addresses are cheap. Verified weight needs an external identity source (a token balance, an allowlist, `r/sys/users`), which the engine supports because `Draw` takes any weights — the realm exposes `Vouch` so an organizer can give a known guest more weight **before** they seal.
- **Weight is chosen by the organizer.** A vouch is a statement by the organizer, on chain and before the seal, not a proof of anything social. It can never be raised after the entrant has sealed.

## 3. Repository layout

```
gno-fairdrop/
├─ gnowork.toml                 workspace file: lets `gno test` resolve p/ from r/ locally
├─ p/fairness/                  the reusable engine (pure functions, no state)
│  ├─ seal.gno                  canonical seal string, digest, verify, seed fold
│  ├─ draw.gno                  canonical roster insert/find, SHA-256 stream, weighted draw
│  ├─ *_test.gno                19 tests incl. distribution, property and golden-vector checks
│  └─ README.md                 API notes for other realms that want to import it
├─ r/fairdrop/                  the realm
│  ├─ fairdrop.gno              state, lifecycle, reads, Proof()
│  ├─ render.gno                gnoweb pages (board, draw, verify, receipt, create)
│  └─ *_test.gno                20 lifecycle + adversarial tests
├─ web/index.html               the live board: reads Proof(id), re-hashes it in the browser, makes seals
├─ JUDGES.md                    the five-minute path for a judge
├─ SECURITY.md                  threat model: adversaries, answers, deliberate limits
├─ demo.mp4                    1m44s walkthrough of the onyx-1 run (CDN-friendly)
├─ scripts/
│  ├─ seal.sh                   make a secret and its seal for one entrant
│  ├─ verify.py                 independent recomputation (no trust in the realm)
│  ├─ deploy.py                 deploy with gnomcp (package first, then realm)
│  ├─ demo-local.sh             full lifecycle on a throwaway local chain
│  └─ test.sh                   lint + tests + path consistency check
└─ docs/
   ├─ local-demo.md             captured output of demo-local.sh
   ├─ onyx-demo.md              the first live onyx-1 run: every tx, seed, winners, verification
   ├─ onyx-draw3.md             the selective run: four tickets, a forfeit, a 3× ticket, one winner
   └─ submission-draft.md       DoraHacks submission text
```

About 1,330 lines of Gno (implementation) and 1,310 lines of tests. MIT licensed — see `LICENSE`.

## 4. The engine: `gno.land/p/…/fairness`

Pure functions only — no package state — so another realm can import it without inheriting anyone's storage:

| function | what it guarantees |
|---|---|
| `Canonical(domain, entrant, weight, secret)` / `Digest(...)` | one exact seal format, domain-bound to the event and chain |
| `VerifySeal(commit, domain, entrant, weight, secret)` | a reveal opens the seal, at the same weight, for the same entrant |
| `IsDigest`, `ValidSecret` | 64 hex chars; printable-ASCII secrets of 16–256 bytes |
| `Seed(domain, chainID, eventID, leaves)` | one deterministic seed from the revealed leaves in canonical order |
| `Insert(roster, ticket)` | canonical (ascending id) order **and** one ticket per entrant, in one call |
| `Find(roster, id)` | binary search over that order |
| `NewStream(seed)`, `Below(n)` | SHA-256 counter-mode stream, rejection-sampled so no residue is favoured |
| `Draw(seed, roster, k)` | `k` distinct winners, probability proportional to weight, without replacement |
| `TotalWeight(roster)` | overflow-checked weight sum |

`p/fairness/README.md` has a worked import example.

## 5. Run it

Requirements: Go ≥ 1.24 and the gno toolchain (`gno`, `gnodev`, `gnokey`), plus `gnomcp` for deploys. The toolchain used to build and test this project was built from
`github.com/gnolang/gno` at commit `a6fa061`; put its `bin/` on your `PATH` (or set `GNO=` to your `gno` binary).

```sh
# unit + integration tests, lint, and a check that every path in the code
# matches gnomod.toml
scripts/test.sh

# the whole lifecycle on a throwaway local chain: 4 accounts seal, 3 reveal,
# 1 forfeits, the draw runs, and an independent verifier checks the result
scripts/demo-local.sh

# deploy to a chain (gnomcp profile names: testnet | local)
scripts/deploy.py --profile testnet

# is the deployment still healthy? packages live + every drawn result
# recomputes from chain state (read-only; signs nothing, spends nothing)
scripts/live-check.py
```

A single draw, by hand, on Onyx:

```sh
REALM=gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop

# organizer opens a draw: 3 winners, max weight 5, 10 min entries, 5 min reveal
gnokey maketx call -pkgpath $REALM -func Create \
  -args "Gnome Tavern launch raffle" -args "1 GNOT + a mug" \
  -args 3 -args 5 -args 600 -args 300 \
  -gas-fee 1000000ugnot -gas-wanted 5000000 -broadcast \
  -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 YOUR_KEY

# entrant: make a secret + seal, then publish only the seal
scripts/seal.sh $REALM 1 g1youraddress... 1
gnokey maketx call -pkgpath $REALM -func Register \
  -args 1 -args "<SEAL from above>" -args 1 ...

# after the entry deadline
gnokey maketx call -pkgpath $REALM -func Reveal -args 1 -args "<SECRET>" ...

# after the reveal deadline — anyone, including a passer-by
gnokey maketx call -pkgpath $REALM -func Draw -args 1 ...
```

## 6. Check a result without trusting it

`scripts/verify.py` re-implements the seal check, the seed fold and the weighted draw, reads the draw's inputs with one `vm/qeval_json` query (`Proof(id)`), and compares:

```
$ scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 \
                    --realm gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop --id 1
draw #1 on onyx-1 · domain gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop#1
entrants: 4 sealed, 3 revealed, 2 winner slot(s)

[ok] seals re-hash from the revealed secrets
[ok] roster is in canonical (ascending address) order
[ok] seed = 298fa4ca9e95c303e4b0307f6ec6f3e075348db279ea56119ced1a502c17cb6a
[ok] winners recomputed from the seed

  #1  g10s2w70kky82hkmv4yj030el6xqksrg0meg7hhh  (weight 2)
  #2  g1zlcss239n057vcxhwpfkt0gacl68lpepqwvphk  (weight 1)

OK — the recorded result follows from the seals, the revealed secrets and the weights on chain.
```

(The hash above is from the local run in `docs/local-demo.md`; on a drawn Onyx event the same command reads the live numbers.)

The same check by hand, from the draw's `verify` page:

```python
import hashlib
leaves = ["<seal1>:<secret1>", "<seal2>:<secret2>"]        # ascending entrant address
payload = "fairdrop/seed/v1|" + domain + "|" + chain_id + "|" + str(event_id) + "|" \
          + "".join(l + "|" for l in leaves)
seed = hashlib.sha256(payload.encode()).hexdigest()
```

The winner order then comes from a SHA-256 counter-mode stream over that seed (`fairness.Draw`), which `verify.py` mirrors line for line.

## 7. Tests

`scripts/test.sh` runs `gno lint` and 39 tests (19 in the engine, 20 in the realm). What they actually pin down:

| area | tests |
|---|---|
| sealing | digest is stable and sensitive to every input; canonical form; upper-case/space-padded seals accepted; wrong weight, entrant, secret or domain rejected; malformed digests and out-of-range secrets rejected |
| seed fold | deterministic; changes with domain, chain, event id, any leaf and leaf order; empty fold still well defined |
| roster | canonical order regardless of arrival order; duplicate entrant, empty id and zero weight refused; binary search |
| draw | deterministic; no repeats; `k=0`, `k<0`, `k>n`, empty roster, all-zero weights; **90/10 weighted split holds over 2,000 seeds**; **four equal tickets each win 21–29 % of 4,000 draws**; **300 randomised rosters (a fixed LCG, so the run is reproducible) each return distinct in-roster winners and the same list twice** |
| the byte stream | a **golden vector**: four `Uint64`s and eight `Below` values pinned to numbers computed independently from the spec, so a change to the hash construction breaks the Go tests, `verify.py` and the browser page together; 20,000 `Below(10)` values land in every bucket within 1 % |
| proof | `Proof(id)` carries one entrant object per ticket in canonical order with seal, secret and rank; exactly one rank 1; no newline that could break a strict JSON parse |
| phase | every deadline checked at the second before and the second of: open → reveal → drawable → drawn, plus cancelled winning over everything |
| realm lifecycle | create → seal 3 → reveal 3 → draw; winners reproducible from public data; drawn page, verify page and receipt all expose the inputs |
| realm refusals | second ticket per address; seal after close; bad digest; reveal of someone else's secret or with the wrong secret; double reveal; reveal without a ticket; draw before the deadline or twice; cancel by a stranger, after close, or twice; unknown event; **a seal from event 1 cannot open a ticket in event 2** |
| weight | vouch before sealing only, capped, creator-only; unvouched entrant cannot claim weight > 1; weight is sealed in |
| forfeit | an unrevealed ticket never wins and is marked `forfeited`; a draw where nobody reveals settles with no winner |
| rendering | table cells escape `\|`; headings keep the title; every link is a gnoweb path (`/r/…`), never `/gno.land/r/…`; unknown paths 404 |

## 8. Design notes

- **Deadlines are block time, not the organizer's word.** `time.Now()` in the VM is the block timestamp, so nobody can close entries early or hold the reveal window open.
- **The draw is permissionless.** Once the reveal window is over, the outcome is already determined; anyone can pay the gas to write it down. The realm also allows an early draw when every sealed ticket has revealed.
- **Realm state is plain data.** Tickets are `[]fairness.Ticket` kept in canonical order; the map of vouches is keyed by address string. No pointer graphs, no package-held state.
- **`Proof(id)`** exists so tooling does not have to scrape rendered pages: one query returns the domain, chain, slots, seed and every ticket with its seal, secret and rank.

### Automated check

`.github/workflows/daily-verify.yml` runs `scripts/live-check.py` every day (and on
every push): both packages must still be `live`, and every draw that has a result
must still recompute through `verify.py`. Read-only — nothing is signed and no gas
is spent — so a green run means the testnet deployment a judge opens today is the
one that still verifies.

## 9. Roadmap

- reveal bond (a missed reveal burns it) to make withholding costly;
- organizer reputation and a draw index across realms;
- an allowlist import (`Vouch` in bulk from a CSV) for community raffles;
- a per-draw `Claim` hook so a prize can be escrowed in a GRC20 token;
- mainnet deploy once a name is registered for the project.
