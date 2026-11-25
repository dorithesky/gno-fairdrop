# DoraHacks 제출 초안 — Gnome Tavern | Gno.land

제출 폼에 그대로 붙일 수 있는 영문 초안입니다. 실제 제출(Submit Build)은 사용자가 결정할 일이라 하지 않았습니다.
데모 영상: `demo.mp4` (1분 44초, 1280×720, 3.2MB) — <https://cdn.jsdelivr.net/gh/dorithesky/gno-fairdrop@main/demo.mp4>
구성안(§4)은 이 영상으로 완성되었습니다(7개 장면, 나레이션).

---

## 1. 기본 정보

- **Hackathon**: Gnome Tavern | Gno.land (DoraHacks, 마감 2026-12-18 10:00 KST)
- **Project name**: FairDrop
- **Tagline**: Raffles whose result anyone can check.
- **Repo**: <https://github.com/dorithesky/gno-fairdrop>
- **Live on testnet**: https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop
- **Chain / packages**:
  - `onyx-1`
  - `gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness` (reusable engine)
  - `gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop` (realm)

## 2. Short description (폼의 "짧은 설명" 칸, 영문)

> FairDrop is a commit–reveal raffle board for gno.land. An organizer opens a
> draw with a prize and a number of winners; entrants publish only a hash of a
> locally generated secret, reveal it once entries close, and the draw — which
> anyone can trigger — takes its seed from those revealed secrets in address
> order. Every winner can be recomputed from public chain data, and the realm
> prints the exact inputs to do it. The commit–reveal mechanics, duplicate-entry
> rule and weighted multi-winner draw ship as a reusable `p/` package so other
> realms can run verifiable draws without rewriting the hard part.

## 3. What judges should try

1. Open <https://onyx.testnets.gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop> — the board explains its own rules on the page.
2. `Create` a draw (one transaction; the page has a copy-paste `gnokey` command).
3. `scripts/seal.sh <realm> <id> <addr>` to make a secret + seal, `Register`, then `Reveal` after the deadline.
4. `Draw` after the reveal window — from any key.
5. `scripts/verify.py --rpc https://rpc.onyx.testnets.gno.land:443 --id <id>` recomputes the seed and the winners from chain state alone.

> Both packages are **live** on `onyx-1` and draw #1 has already run there end to
> end (3 seals, 3 reveals, 1 draw) — see `docs/onyx-demo.md` for every
> transaction hash and the seed. A draw of your own takes four transactions and
> about fifteen minutes, because the entry and reveal windows are block time.

## 4. Demo video (built: `demo.mp4`, 1m44s) — original outline

| time | shot |
|---|---|
| 0:00–0:25 | The problem: a raffle whose result nobody can verify. "Trust the organizer" is the only guarantee today. |
| 0:25–0:50 | The board page (open draw, the four phases, the seal recipe printed on the page). |
| 0:50–1:20 | Organizer `Create` in gnokey; the page updates with the deadline and the entrant list. |
| 1:20–1:55 | Entrant: `scripts/seal.sh`, copy the seal, `Register`; show the seal on chain and that the secret is nowhere on chain. |
| 1:55–2:20 | Entries close; two entrants `Reveal`; the third stays sealed and is marked `forfeited`. |
| 2:20–2:45 | Anyone presses `Draw`; winners, seed and receipt appear; open the `verify` page. |
| 2:45–3:00 | `scripts/verify.py` recomputes the result in Python; then the reusable `p/` package: "any realm can import this". |

## 5. Submission checklist

- [x] real Gno components (one `p/` package + one `r/` realm, ~1,330 lines + 940 lines of tests)
- [x] `gno test` green (32 tests) and `gno lint` clean
- [x] deployed to `onyx-1` and **live**; one full draw recorded on chain (`docs/onyx-demo.md`)
- [x] README (what it is, how to run, how to verify, what is deployed, limits)
- [x] public repository — <https://github.com/dorithesky/gno-fairdrop>
- [x] demo video — `demo.mp4` at the repository root, streamed from jsDelivr
- [ ] DoraHacks "Submit Build" (user decision)

## 6. 제출 시 주의 (사용자용 메모)

- 저장소는 공개여야 하고, 심사 시점에 링크가 살아 있어야 합니다. `hackathons/gno-fairdrop/`를 그대로 올리면 됩니다.
- 프로젝트 이름에 "Gno" 접두를 쓰지 않았습니다(FairDrop).
- 테스트넷 링크가 `parked` 상태로 심사에 들어가면 감점 위험이 있으니, 제출 전에 승인 여부를 확인하는 것이 좋습니다(`scheduled-actions/fairdrop-onyx-승인-확인`이 이 일을 감시합니다). 승인이 늦어지면 Discord `#gnome-tavern-hackathon`에 tx 두 건과 함께 요청하세요.
- 승인 요청 후에는 같은 경로로 재배포하지 마세요. 승인은 "그 시점의 소스 해시"에 붙습니다.
