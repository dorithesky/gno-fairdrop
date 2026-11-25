# Onyx testnet run — one real draw, end to end

Captured live output of one full FairDrop lifecycle on the Gno.land testnet
`onyx-1`, driven through gnomcp (profile `testnet`) with the agent key.
Unlike `local-demo.md`, every transaction below is on a public chain and stays
there; the pages linked at the end are the ones a demo video can film.

Date of the run: 2026-11-25, 00:33–00:49 UTC (09:33–09:49 KST).

## 1. Activation

Both packages were deployed on 2026-11-24 and parked, because Onyx runs
`vm:p:code_submission_policy = inert`. A package approver then enabled them, so
on 2026-11-25 both report `live`:

| package | path | status | deploy tx | height |
|---|---|---|---|---|
| engine | `gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness` | **live** | `569e8357461bdf0c93df2ba66657a7a5a32c5db9ef0db3d160b9da093e5e4420` | 1375256 |
| realm | `gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop` | **live** | `a43cb245c92714ad7d30a2eed0ea5d75e75f58073ff5bcc6f9320029c710ff8d` | 1375265 |

Status was read from `vm/qpkgmeta_json` at 2026-11-25T00:31:30Z and the realm
then rendered its first page, which is the check that matters: a parked package
answers `package_parked`, a live one renders. No code changed between deploy and
approval — the same source bytes that were parked are the ones now serving.

## 2. The draw

`Create` opened draw #1 on the realm, with the agent key as organizer:

```
func  Create
args  "FairDrop launch raffle", "1 GNOT + a Gnome Tavern mug", 3, 5, 600, 300
tx    0d6ea9b439743fd4d99a03e5d11cf67b6097b0f73d59ec936b225a87443c2049
block 1389145   → returns id 1
```

Three entrants, one key each (`default` is the agent key; `p2` and `p3` were
generated for this run and funded from the Onyx faucet, 50 GNOT each):

| key | address | faucet tx |
|---|---|---|
| `default` | `g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt` | (already funded) |
| `p2` | `g1stakw7kwl9q7ks78h3ve90urkh07eqzagmcr0p` | `19caa6a302c5eeb3d7780b85d8ae5db90cc72a710d5c6eb8f3240034f5a33936` |
| `p3` | `g1x2khp0na62096jkyjjps7zzvezklm6jte2kahu` | `f8ed7aa0bc96e50933d2b8da389e1acb1d49d0f837c310252259a1013b58d436` |

Each entrant made its secret locally and published only the seal, with the
repo's own rule — `sha256("fairdrop/seal/v1|<realm>#1|<address>|1|<secret>")`,
the same string `fairness.Canonical` hashes:

| # | entrant | weight | secret (revealed later) | seal (published) |
|---|---|---|---|---|
| 1 | `g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt` | 1 | `b20110697f41e5f135644ad6fabb8915d31c652d00dcfdcfbdcfa8749416dd67` | `457ea51a1c175793b5767cdca3eabb2f540ed53154a8a23e9df6491788008887` |
| 2 | `g1stakw7kwl9q7ks78h3ve90urkh07eqzagmcr0p` | 1 | `c3afa8f2623023838209d5211b5e1ea4da1a1575f78d501528aba378e5c160e2` | `70c1b705bc23b5a6eadabfdbbbbc1f5a0146dc326873d09a971462b56845dd76` |
| 3 | `g1x2khp0na62096jkyjjps7zzvezklm6jte2kahu` | 1 | `ae38354e1b18b3a70f466b01a6f0b9499a29e33c6b6bfc62bb4e9eeb3e2df5bd` | `e5f26e741442ce250439660af0dc5a734aaf9874dae61722197b25d3b5fedfd1` |

### Every transaction, in order

| phase | key | call | tx hash | height |
|---|---|---|---|---|
| open | default | `Create` | `0d6ea9b439743fd4d99a03e5d11cf67b6097b0f73d59ec936b225a87443c2049` | 1389145 |
| open | default | `Register(1, seal, 1)` | `54072d4a9d4778846c62e3f3e42efdbffba4b036941d4afd565b20924ed0105d` | 1389148 |
| open | p2 | `Register(1, seal, 1)` | `432b2d049d3bbfb29833439b12fc19495c0070880fda9c2e8be468792b191ff4` | 1389149 |
| open | p3 | `Register(1, seal, 1)` | `0bb06a7af11adead8e3d30deb7e87f01eb2385b7ebae14b36d5e9d4dea0a60a1` | 1389150 |
| reveal | default | `Reveal(1, secret)` | `9848b9c687ab09a402dabfbb0e50d77739554c15bfe3b1ad005dd38bdf9543f3` | 1389328 |
| reveal | p2 | `Reveal(1, secret)` | `8661c031ffaf2e246fde57ccca3407bf06e80227b0c482d1ed0dd3a361446432` | 1389329 |
| reveal | p3 | `Reveal(1, secret)` | `50b2668c311405f64595e686b3a7d29afd608163de2570f678b906e15b73bd9c` | 1389330 |
| draw | default | `Draw(1)` | `f2eb53ab1911c9f242f57298786fc18ea38031301798fdc4b80cf5bf3bf0fc66` | 1389401 |

### Timeline (block time, which is what the realm enforces)

| phase | window (UTC / KST) |
|---|---|
| entries | 2026-11-25 00:33 – 00:43 · 09:33 – 09:43 KST |
| reveal | 2026-11-25 00:43 – 00:48 · 09:43 – 09:48 KST |
| draw | from 00:48 · 09:48 KST — drawn at block 1389401 |

The three seals landed inside the entry window and the three reveals inside the
reveal window; nothing was sent outside its phase, and no call was retried.

## 3. Result

```
seed  65be7f45ab44a8f7f23f90194c64d8b793f90218688a8b42e926d0d6a61e546e
```

| rank | winner | weight |
|---|---|---|
| 1 | `g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt` | 1 |
| 2 | `g1stakw7kwl9q7ks78h3ve90urkh07eqzagmcr0p` | 1 |
| 3 | `g1x2khp0na62096jkyjjps7zzvezklm6jte2kahu` | 1 |

With three winner slots and three revealed tickets, every entrant wins — the
slot count in the brief, not a quirk of the draw. What the run proves is that
the four phases execute on chain with block-time deadlines; a smaller `slots`
would make the winner list selective on the next draw.

## 4. Independent verification (no trust in the realm's pages)

`scripts/verify.py` re-implements the seal check, the seed fold and the weighted
draw, reads the inputs with one `vm/qeval_json` query, and compares:

```console
$ scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 \
                    --realm gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop --id 1
draw #1 on onyx-1 · domain gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop#1
entrants: 3 sealed, 3 revealed, 3 winner slot(s)

[ok] seals re-hash from the revealed secrets
[ok] roster is in canonical (ascending address) order
[ok] seed = 65be7f45ab44a8f7f23f90194c64d8b793f90218688a8b42e926d0d6a61e546e
[ok] winners recomputed from the seed

  #1  g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt  (weight 1)
  #2  g1stakw7kwl9q7ks78h3ve90urkh07eqzagmcr0p  (weight 1)
  #3  g1x2khp0na62096jkyjjps7zzvezklm6jte2kahu  (weight 1)

OK — the recorded result follows from the seals, the revealed secrets and the weights on chain.
```

The seed string it folds, as the verify page prints it:

```
fairdrop/seed/v1|gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop#1|onyx-1|1|457ea51a1c175793b5767cdca3eabb2f540ed53154a8a23e9df6491788008887:b20110697f41e5f135644ad6fabb8915d31c652d00dcfdcfbdcfa8749416dd67|70c1b705bc23b5a6eadabfdbbbbc1f5a0146dc326873d09a971462b56845dd76:c3afa8f2623023838209d5211b5e1ea4da1a1575f78d501528aba378e5c160e2|e5f26e741442ce250439660af0dc5a734aaf9874dae61722197b25d3b5fedfd1:ae38354e1b18b3a70f466b01a6f0b9499a29e33c6b6bfc62bb4e9eeb3e2df5bd|
```

## 5. Pages (gnoweb, public)

- board — <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop>
- draw #1 — <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop:event/1>
- verify — <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop:event/1/verify>
- receipts — `…/fairdrop:event/1/receipt/1` (and `/2`, `/3`)

## 6. How it was driven

gnomcp (profile `testnet`, agent key `default`), through small MCP-over-stdio
calls; no `gnokey` was needed because gnomcp signs with the keystore it holds:

| step | tool |
|---|---|
| read the status and the pages | `gno_status`, `gno_render` (`path: event/1`, `event/1/verify`) |
| open the draw | `gno_call` — `Create` |
| make and fund the other two entrants | `gno_key_generate`, `gno_faucet_fund` |
| seal / reveal with each key | `gno_call` — `Register`, `Reveal` with `key: default|p2|p3` |
| settle it | `gno_call` — `Draw` |
| check the result | `scripts/verify.py` |

Textbook equivalent, for one entrant, is in `README.md` §5; the only difference
is that the gas is paid by gnomcp's keys (about 0.02 GNOT per call), so the run
touched no wallet of the user's.

## 7. State of the chain after the run

Event count is 1. Draw #1 is `drawn`; the realm holds no funds and nothing else
was written. `p2` and `p3` each still hold their faucet grant minus gas, and
were left in place so the same run can be replayed or filmed without new keys.
No second draw was opened: one lifecycle is what this verification needed.
