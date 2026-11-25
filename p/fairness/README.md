# fairness — the engine behind FairDrop

Pure functions, no package state. Import it from a realm and keep your own storage; a realm that holds nothing but plain data stays upgradable and easy to audit.

```gno
import "gno.land/p/g1k6cl2huxpps9fxls8s.../fairness"
```

(Use the full path as deployed — see the repository README.)

## Sealing an entry

```gno
domain := "gno.land/r/you/raffle#1"          // realm path + event id
commit := fairness.Digest(domain, entrant.String(), int64(weight), secret)
// -> 64-char hex; publish this, keep the secret

// later, when the entrant reveals:
ok := fairness.VerifySeal(commit, domain, entrant.String(), int64(weight), secret)
```

`Digest` is `sha256("fairdrop/seal/v1|<domain>|<entrant>|<weight>|<secret>")`. Because the domain, entrant and weight are inside, a seal cannot be replayed in another event, claimed by another address, or reused at another weight. `IsDigest` and `ValidSecret` are the input checks a realm should run before storing anything.

## Folding the seed

```gno
leaves := []string{}                          // in canonical (ascending entrant id) order
for each revealed ticket: leaves = append(leaves, fairness.Leaf(t.Commit, t.Secret))
seed := fairness.Seed(domain, chainID, eventID, leaves)
```

`Leaf` is `<commit>:<secret>`; `Seed` folds `fairdrop/seed/v1|<domain>|<chain>#<id>|<leaf>|…` into one digest. Two events with identical reveals get different seeds, and a seed cannot be moved between chains.

## Drawing winners

```gno
winners := fairness.Draw(seed, roster, k)     // []string of ticket IDs, rank 1..k
```

`roster` must be in canonical order — that is what `Insert` maintains:

```gno
var roster []fairness.Ticket
roster, err := fairness.Insert(roster, fairness.Ticket{ID: addr.String(), Weight: 1, Commit: commit})
// err != nil when that ID already holds a ticket
```

`Draw` walks a SHA-256 counter-mode stream (`NewStream(seed)`), picks a weighted position with `Below(totalWeight)`, and removes the winner before the next pick, so nobody wins twice. `Below` rejects values above the largest multiple of `n` to avoid modulo bias.

## What the caller owes

- keep the roster in the order `Insert` produced — a different order yields a different (still deterministic) draw, which would not match the seed recipe others verify against;
- fold **only revealed** tickets, and treat an unrevealed one as forfeited;
- store the seed and every revealed secret: they are the receipt.
