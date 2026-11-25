# Local demo — the whole lifecycle with real transactions

`scripts/demo-local.sh` boots a throwaway `gnodev` node, deploys both packages
with `MsgAddPackage`, and runs one draw with four funded accounts: four tickets
sealed, three revealed, one deliberately forfeited, then the draw, then an
independent recomputation of the result.

The node, the keys and the chain state exist only for the duration of the
script — the addresses and tx hashes below are from one such run.

```console
$ scripts/demo-local.sh
== four local accounts
0. alice (local) - addr: g1ttfwcq0nyrf0pnhcy03jfdruvzaqe8s8t3s4yg 
1. bob (local) - addr: g10s2w70kky82hkmv4yj030el6xqksrg0meg7hhh 
2. carol (local) - addr: g1zlcss239n057vcxhwpfkt0gacl68lpepqwvphk 
3. dave (local) - addr: g1222mpzuagt6kw50ps5ajkzfnvl75fph7hsqyeu 

== local node
   rpc http://127.0.0.1:26657 · gnoweb http://127.0.0.1:8888

== deploy
agent     g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt
package   gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness
realm     gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop
== deploying package gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness
Signed by: agent test1 (g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5)
AddPackage succeeded
TxHash:  a1853cc4246a2809ad42fc861518b47318dab80cfd4586406a206fdaf4878bfa
Height:  5
GasUsed: 16986032
Package: live
   live
== deploying realm gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop
Signed by: agent test1 (g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5)
AddPackage succeeded
TxHash:  27b7a41e7df1c50102c6d82d2bdca0fe1c2f9e52dae51b4d5202ad895406c9fc
Height:  7
GasUsed: 51568262
Package: live
   live

== open a draw: entries close in 30s, reveal window 30s, 2 winners
   alice    Create    TX HASH:    YRZcYFKDsOvLMgXIJxYm7tb5BdIDCxQY6qmIyE2BkjI= 

== seal four tickets (bob carries weight 2 by the organizer's vouch)
   alice    Vouch     TX HASH:    RIXAAE4JXfQxj6B2hbRwpyB86EyAU9XAlVcfr5qifMM= 
   alice    Register  TX HASH:    2xvPOq3SKZdQu2/uonu3cL+IjLX6TdndOVl/kfGVxwM= 
   bob      Register  TX HASH:    W/dK7yFS4QXJcMvd5DeDc6xhZB4jKoe/A4Aua3Jd+5c= 
   carol    Register  TX HASH:    l2lmk62R4LiYb10g/6VxDA3nyhA5ZALdiywHVbncEVM= 
   dave     Register  TX HASH:    XM2Qzv4xYojuH+hfruPLIcCE5B1bo33uxfYs7cBT9+4= 

== entries close; wait out the window
== reveal (dave never does: his ticket forfeits)
   alice    Reveal    TX HASH:    Z8DNkaxnOHlVdfzpnmnVY+aICfPwMrwKRCB0Aqw6RY4= 
   bob      Reveal    TX HASH:    WbgOUcOVQT7k2h0H8YujCjlRGDqH6fi5qpu2ldmQ+fk= 
   carol    Reveal    TX HASH:    64eiXP89X318+DOHJI/dee5w+xqrBModfP9QtYjg2N0= 

== reveal window ends
== draw (dave pays the gas, anyone may)
   dave     Draw      TX HASH:    caCrmCkZ2nPCLXRtVqgJiVn/IOxehqySBUVigilANAw= 

== independent verification (no trust in the realm's pages)
draw #1 on dev · domain gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop#1
entrants: 4 sealed, 3 revealed, 2 winner slot(s)

[ok] seals re-hash from the revealed secrets
[ok] roster is in canonical (ascending address) order
[ok] seed = 298fa4ca9e95c303e4b0307f6ec6f3e075348db279ea56119ced1a502c17cb6a
[ok] winners recomputed from the seed

  #1  g10s2w70kky82hkmv4yj030el6xqksrg0meg7hhh  (weight 2)
  #2  g1zlcss239n057vcxhwpfkt0gacl68lpepqwvphk  (weight 1)

OK — the recorded result follows from the seals, the revealed secrets and the weights on chain.

== the pages
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop  (FairDrop - gno.land)
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop:event/1  (fairdrop · realm by g1k6...f2yt - gno.land)
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop:event/1/verify  (fairdrop · realm by g1k6...f2yt - gno.land)
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop:event/1/receipt/1  (fairdrop · realm by g1k6...f2yt - gno.land)
   200  http://127.0.0.1:8888/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop:create  (fairdrop · realm by g1k6...f2yt - gno.land)

== proof blob from the chain
height: 0
data: ("{\"event\":1,\"domain\":\"gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop#1\",\"chain_id\":\"dev\",\"slots\":2,\"seed\":\"298fa4ca9e95c303e4b0307f6ec6f3e075348db279ea56119ced1a502c17cb6a\",\"entrants\":[{\"address\":\"g10s2w70kky82hkmv4yj030el6xqksrg0meg7hhh\",\"weight\":2,\"seal\":\"735e47c6939a71933a73105eaf002da15af4bde302f9ec24bdb60ead58e1d941\",\"secret\":\"bob-secret-0123456789abcdef01\",\"rank\":1},{\"address\":\"g1222mpzuagt6kw50ps5ajkzfnvl75fph7hsqyeu\",\"weight\":1,\"seal\":\"cda4d4b1bf81a6ebfbaee912181ea3fbff2fb776077550a0cb3b27c509f83215\",\"secret\":

ok — the node and every key it used are gone with /tmp/fairdrop-demo
```

## What the run shows

- **Deploys are real transactions**: the engine lands `live` at height 5 and the realm at height 7 (a `dev` chain enables code immediately; Onyx parks it — see the README).
- **Ten transactions across four identities**: `Create`, `Vouch`, four `Register`, three `Reveal`, one `Draw`. The draw is sent by `dave`, who never revealed — the point being that *anyone* can settle a draw, and a forfeited ticket cannot be promoted by settling it.
- **The organizer's vouch carried weight 2 into bob's ticket**, and bob's seal commits to that weight, so it could not be changed afterwards.
- **The result was recomputed outside the realm**: `scripts/verify.py` re-hashed every seal, re-folded the seed and re-ran the weighted draw, and matched the recorded winners.
- **The pages are live**: all five gnoweb routes answer 200 on the local node.

Reproduce it with `scripts/demo-local.sh`; it needs `gno`, `gnodev`, `gnokey`
and `gnomcp` on `PATH`, and leaves nothing behind.
