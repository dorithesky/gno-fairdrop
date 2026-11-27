# FairDrop — threat model

A raffle is fair when nobody can make a particular entrant win, and when anybody
can prove that afterwards. This file states what FairDrop defends, how, what it
does not defend, and where each claim is enforced in code (file) and pinned by a
test (name).

## What is at stake

| asset | held by | at risk from |
|---|---|---|
| the outcome (who wins, in what order) | nobody — it is a function of public data | organizer, entrants, whoever writes the page |
| the prize | outside the realm; FairDrop never holds funds | the realm itself, if it ever touched money |
| users' gas and storage deposits | each caller | a front-end, or a roster so large the draw is expensive |
| the meaning of "draw #3" | the realm path | a seal or a seed replayed from another event or chain |

## Adversaries and the answers

### A1 — the organizer wants a chosen winner

*Sees:* the seals. *Cannot see:* the secrets.
*Cannot:* close entries early (deadlines are `time.Now()`, the block clock —
`fairdrop.gno`, `phase()`), remove or re-weight a ticket once sealed (the weight
is inside the digest — `seal.gno`, `Canonical`), add a ticket after close
(`Register` refuses when the phase is not `open`), or open a second ticket for one
address (`fairness.Insert`).
*Also:* an organizer who vouches weight does it **before** the entrant seals
(`Vouch`), so a weight cannot be handed to whoever turns out to be winning.

### A2 — an entrant wants to choose their value after seeing the others

`Reveal` re-hashes the submitted secret over the *stored* seal, entrant and
weight, and refuses anything that does not open it (`VerifySeal`). A reveal is
accepted only inside the reveal window, and only once (`fairdrop.gno`, `Reveal`).

### A3 — someone lifts a seal or a seed into another event or chain

The seal domain is `realm path + "#" + event id` (`Domain()`), and the seed fold
adds the chain id (`Seed(domain, chainID, eventID, leaves)`). A seal made for draw
1 cannot open a ticket in draw 3; identical reveals in two events give different
seeds. Pinned by *"a seal from event 1 cannot open a ticket in event 2"* and the
seed-fold tests that vary domain, chain and event id.

### A4 — a front-end lies about the result

The page is not trusted and does not need to be. `Proof(id)` returns the raw
inputs (domain, chain, slots, seed, every ticket with seal, secret and rank) in one
query, and the same arithmetic exists twice off chain: `scripts/verify.py` in
Python, and the browser page, which re-hashes with WebCrypto and shows a red check
if anything disagrees. Two independent implementations plus the realm is three-way
agreement, or the result is wrong.

### A5 — a stranger griefs the draw

`Draw` is permissionless once the reveal window ends, because by then the outcome
is already fixed — whoever writes it down cannot change it. Anyone may draw, so a
single passive observer is enough for liveness; drawing twice is refused (`Seed`
is already set).

### A6 — a caller tricks the realm into paying for their state

The realm holds no funds and never sends a transaction, so there is nothing to
extract. Every entry point starts with `runtime.AssertOriginCall()`, so calls that
arrive from another realm (a wrapper playing on someone's behalf) are refused —
the same pattern used in `r/tavernfour`.

## Deliberate limits

- **Withholding.** An entrant who seals and never reveals forfeits, but *choosing*
  whether to reveal changes which leaves the seed folds over. A withholder can
  therefore move the outcome away from the seed they would otherwise have produced.
  They cannot promote anyone: their own ticket is gone and no revealed secret can be
  rewritten. A production realm can add a bond that a missed reveal burns; the
  engine leaves that policy to the realm that uses it (README §2, "Limits").
- **One address is one ticket, not one person.** Addresses are cheap. Verified
  weight needs an identity source outside the realm (a token balance, an
  allowlist, `r/sys/users`). `Draw` takes any weights, so a realm can supply them.
- **Draw cost grows with the roster.** `Slots` is capped at 100 and weights at 100,
  but the number of tickets is not capped: drawing runs the stream once per winner
  over the whole roster, and the drawer pays the gas. A large public raffle should
  cap its roster or expect a costlier draw.
- **Not audited.** The code is small and tested, but no third party has reviewed
  it. Treat "tested" and "audited" as different words.
- **Out of scope.** Chain-level consensus failures, a compromised RPC endpoint
  (the page and `verify.py` both read from a node — compare two nodes if you care
  that much), and the prize itself, which FairDrop does not custody.

## Where to look

| claim | code | test |
|---|---|---|
| one seal format, domain-bound | `p/fairness/seal.gno` `Canonical`/`Digest` | `TestDigestIsStableAndSensitive`, `TestCanonicalShape` |
| a reveal must open its seal | `VerifySeal`, `r/fairdrop/fairdrop.gno` `Reveal` | `TestVerifySeal`, realm reveal refusals |
| canonical roster, one ticket per address | `p/fairness/draw.gno` `Insert` | `TestInsertKeepsCanonicalOrderAndRejectsDuplicates` |
| deterministic, weighted, without replacement | `Draw`, `Stream.Below` | `TestDrawRespectsWeights`, `TestDrawUniformity`, `TestDrawEdgeCases` |
| deadlines are block time | `phase()` | `TestDrawTwiceRefused` (before the window, the same refusal path) |
| anyone may draw, only once | `Draw` | `TestDrawTwiceRefused` |
| a forfeit never wins | `Draw` over revealed leaves only | `TestUnrevealedTicketForfeitsAndDoesNotWin` |

## Reporting

Found something? Open an issue at
<https://github.com/dorithesky/gno-fairdrop/issues> — this is a testnet project
with no funds in custody, so issues are public on purpose.
