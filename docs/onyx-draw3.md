# Onyx draw #3 — a selective draw, with a forfeit and a weighted ticket

The first run (`onyx-demo.md`) proved the lifecycle: four phases with block-time
deadlines, on a public chain. Its slot count happened to equal its ticket count, so
everybody won. This run is the one a judge should look at, because it is a draw whose
outcome *selects*: **four tickets, one winner, one forfeit, one ticket vouched to a
weight of three.**

Run on 2026-11-27, 21:04–21:13 UTC (2026-11-28 06:04–06:13 KST) on `onyx-1`, with
four separate keys. Every transaction below is public and final.

## 1. The draw

```
func  Create
args  "One winner of four", "5 GNOT", slots 1, maxWeight 5, entries 240s, reveal 240s
tx    70fb46a80ee5e12e1c2cef59b78563489496d5d8a3e9fa73c02012b8aa5fb77f
block 1459591   → returns id 3
```

Before anyone sealed, the organizer vouched a weight of three onto one known guest —
the only way weight can ever be granted, and only *before* that entrant seals:

```
func  Vouch(3, g1yjm4uj3zgnvgwnmw7ur87d5edw9wjc33vp3f9w, 3)
tx    8d404f954283cd3dfa310f37228be0ec8a326bbd33cb0784992d09867f83a2bd
block 1459592
```

Four tickets, each from its own key. Every seal is the SHA-256 of
`fairdrop/seal/v1|<realm>#3|<address>|<weight>|<secret>`, made off chain; only the
digest went on chain:

| # | entrant | weight | seal (published while entries were open) | revealed? |
|---|---|---|---|---|
| 1 | `g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt` | 1 | `162019c4161bc4563d07895baf06a5d14e67d2d72635b06246ebc67304394a4c` | yes |
| 2 | `g1stakw7kwl9q7ks78h3ve90urkh07eqzagmcr0p` | 1 | `9e86911ff3373faf4f52d8ce90af202fb5c29c6f1ac20620ba88c1669afb9738` | **no — forfeit** |
| 3 | `g1x2khp0na62096jkyjjps7zzvezklm6jte2kahu` | 1 | `4f0225c0ce24043af6b53b5bf9323da92998b428b107e7054faf1fc32d95dd91` | yes |
| 4 | `g1yjm4uj3zgnvgwnmw7ur87d5edw9wjc33vp3f9w` | 3 | `a5277ad0d2c1da34988939b26a9d63eafb80a62b2651395c94eaaa75a0625359` | yes |

### Every transaction, in order

| phase | key | call | tx hash | height |
|---|---|---|---|---|
| open | `default` | `Create(…)` | `70fb46a80ee5e12e1c2cef59b78563489496d5d8a3e9fa73c02012b8aa5fb77f` | 1459591 |
| open | `default` | `Vouch(3, p4, 3)` | `8d404f954283cd3dfa310f37228be0ec8a326bbd33cb0784992d09867f83a2bd` | 1459592 |
| open | `default` | `Register(3, seal₁, 1)` | `6a5bdddcd9e812149ee53c0014f5e36a86eeca13cd3ab9eed16774f7c576b133` | 1459593 |
| open | `p2` | `Register(3, seal₂, 1)` | `f8194d27a89ed769ada54124cfd0f7db4082d3b5a149daa96cdd2d259fbe5d3b` | 1459594 |
| open | `p3` | `Register(3, seal₃, 1)` | `7d291112584126717baf00e34758d7552567117e2e4a19423ab7b52ecae79590` | 1459595 |
| open | `p4` | `Register(3, seal₄, 3)` | `2dd10e92a3d931b98de73f0a7518d4c2bc2e42664ebcd4bd0273cf5627e624f5` | 1459596 |
| reveal | `default` | `Reveal(3, secret₁)` | `bd82527f29a8c5d120bb2424995ee621970c40f22b0fbeb3df102962dbb0574e` | 1459671 |
| reveal | `p3` | `Reveal(3, secret₃)` | `df9da31056f5e3d520183b7ac340e0a2fd2921418d3e2ed26e94a542f7dea275` | 1459672 |
| reveal | `p4` | `Reveal(3, secret₄)` | `b5c403afc7415133ac6b9cdb9aa157b68ab3fff079090f3a7a4ab4a1953ae800` | 1459673 |
| draw | `default` | `Draw(3)` | `59f317092d0192752802f3bbec3b24e49b4acab0e37a5b9a779c272bd771e26d` | 1459731 |

`p2` sealed and never revealed. That is the documented forfeit: the ticket is
dropped from the seed fold and cannot win, and the realm's pages mark it
`forfeited`.

The draw landed after the reveal window closed (block 1459731, entries closed at
1459596+). No call was sent outside its phase and none was retried.

## 2. Result

```
seed  5ad76a4d08901cccd45144d1a11518c13e2a122bc52bb72e597fc731260a3f0f
```

| rank | winner | weight |
|---|---|---|
| 1 | `g1yjm4uj3zgnvgwnmw7ur87d5edw9wjc33vp3f9w` | 3 |

Three revealed leaves, weights 1 : 1 : 3 — a 60 % share for the vouched ticket. It
won the only slot, which is what a weighted draw of one from three looks like when
it happens; the same seed with 4,000 replays would give it ~60 %.

## 3. Independent verification

```console
$ scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --id 3
draw #3 on onyx-1 · domain gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop#3
entrants: 4 sealed, 3 revealed, 1 winner slot(s)

[ok] seals re-hash from the revealed secrets
[ok] roster is in canonical (ascending address) order
[ok] seed = 5ad76a4d08901cccd45144d1a11518c13e2a122bc52bb72e597fc731260a3f0f
[ok] winners recomputed from the seed

  #1  g1yjm4uj3zgnvgwnmw7ur87d5edw9wjc33vp3f9w  (weight 3)

OK — the recorded result follows from the seals, the revealed secrets and the weights on chain.
```

The same check runs in a browser tab with no server at all:
<https://dorithesky.github.io/gno-fairdrop/> (draw #3 is the newest, so it is the one
the page opens on).

## 4. The seed preimage, as the realm prints it

```
fairdrop/seed/v1|gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop#3|onyx-1|3|
  162019c4161bc4563d07895baf06a5d14e67d2d72635b06246ebc67304394a4c:b40a44b56226f057011505fe79bfbb179f61d0312e2a7e763ccacf078697fda2|
  4f0225c0ce24043af6b53b5bf9323da92998b428b107e7054faf1fc32d95dd91:b6e17b046b216ed0073df6fcd68911d1e0e7f6eac57248e31b7d35d107308974|
  a5277ad0d2c1da34988939b26a9d63eafb80a62b2651395c94eaaa75a0625359:3a2eeea8c8ae8a95996065e5f75fa7bd4089fb31d5c06b7ca43834e097d66aac|
```

(shown with line breaks for width; the fold is one line, in ascending address order)

## 5. Also on chain: a draw that was cancelled

Draw #2 was opened, took three seals, and was then cancelled by its organizer while
entries were still open — the cancel path, on the record:

| step | tx | height |
|---|---|---|
| `Create` draw #2 (*“Onyx draw #2 — one winner of four”*) | `ed0650d8e17b6bf69ec744bc7b1a163b2373eb6f64b99a010e4bf44a355b2567` | 1459578 |
| `Cancel(2)` by the organizer | `ddcdc2441ecc06527818fb7d8afb7355235c9d457c50b787c4035223b43c1eb9` | 1459588 |

`event/2` renders as `cancelled` and can never be drawn. The realm keeps it as
history rather than deleting it, which is what a board should do.

## 6. Pages

- board — <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop>
- draw #3 — `…/fairdrop:event/3`
- verify — `…/fairdrop:event/3/verify`
- receipt for the winner — `…/fairdrop:event/3/receipt/1`
- the browser board — <https://dorithesky.github.io/gno-fairdrop/>
