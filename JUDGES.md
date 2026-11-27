# FairDrop — the five-minute path for a judge

Everything below is live on a public chain and needs no setup. The times are what
each step takes if you read along; nothing here asks you to trust a screenshot.

## 0:00 — the realm, as gnoweb renders it

<https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop>

You land on the board: every draw this realm has ever held, with its phase read
from block time. Open draw **#3** — *One winner of four* — and you get the roster,
the deadline clock, the exact `gnokey` command for every action the table accepts
right now, and, once drawn, the seed and the winners.

`…/fairdrop:event/3` is the draw. `…/fairdrop:event/3/verify` is the page that
prints the seed preimage, so the result can be recomputed by hand.

What to notice: there is no frontend to install and no indexer in between. The
realm is the app.

## 0:40 — the same draw, recomputed in your browser

<https://dorithesky.github.io/gno-fairdrop/>

The page reads `Proof(3)` from the realm over one public RPC call and then, in
the tab, re-hashes every revealed secret into its seal, folds the seed, and walks
the same weighted draw the package does. Four checks, each either green or red:
seals, canonical order, seed, winners. The `<details>` block under the checks
shows the exact string the seed is folded from, and the arithmetic — no library,
no server, nothing to take on faith.

## 1:30 — the engine is a package, not a monolith

`p/fairness` is ~350 lines of pure functions with no state and no wallet:
`Digest` (the one seal format), `VerifySeal`, `Seed` (the fold), `Insert`
(canonical order, one ticket per address), `Draw` (weighted, without replacement,
over a SHA-256 counter stream). Any other realm can import it — `p/fairness/README.md`
has a worked example. The realm on top owns only the lifecycle, the storage and
the pages.

## 2:30 — run the tests yourself

```sh
git clone https://github.com/dorithesky/gno-fairdrop && cd gno-fairdrop
scripts/test.sh          # lint + 39 tests + a path/gnomod consistency check
```

The suite pins the parts that would be silent if they broke: the digest is
sensitive to every input; a seal from one event cannot open a ticket in another;
the 90/10 weighted split holds across 2,000 seeds; four equal tickets each win
21–29 % of 4,000 draws; a forfeited ticket never wins; the realm refuses a second
ticket per address, a seal after close, a draw before the deadline and a draw
twice.

`scripts/demo-local.sh` runs the whole lifecycle on a throwaway chain in about two
minutes — deploy, four entrants, three reveals, one forfeit, the draw, then the
independent verifier — if you prefer to watch it rather than read it.

## 3:30 — check the result without the realm's help

```sh
scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --id 3
```

It re-implements the seal check, the seed fold and the weighted draw in Python,
reads the inputs with one `vm/qeval_json` query, and compares them with what the
chain recorded. The browser page and this script share no code: two independent
implementations agree with the realm, or the realm is wrong.

## 4:15 — try to break it

Each line is refused by the realm, and each has a test named after it:

| attempt | answer |
|---|---|
| register a second ticket from the same address | refused — one ticket per address |
| seal after entries closed | refused — the deadline is block time |
| reveal someone else's secret, or a secret that does not open the seal | refused — the realm re-hashes it |
| reveal twice, or reveal without a ticket | refused |
| draw before the reveal window ends, or draw twice | refused |
| cancel someone else's draw, or cancel after entries closed | refused |
| take a seal made for draw 1 and open a ticket in draw 3 | refused — the event and realm are inside the digest |
| vouch a weight onto an entrant who has already sealed | refused — weight is sealed in, not assigned later |

## 4:45 — what it does not promise

Stated in the README and on the page, not hidden: a ticket that never reveals
forfeits, but the *choice* to withhold shifts which leaves the seed folds over, so
a withholder can move the outcome away from the seed they would otherwise have
produced (they cannot promote anyone). One address is one ticket, not one person.
The engine has no bond; a production realm can add one that a missed reveal burns.

Contact for judging questions: the DoraHacks build message thread.
