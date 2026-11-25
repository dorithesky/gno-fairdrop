package fairdrop

// Lifecycle tests for the FairDrop realm: sealing, closing, revealing,
// drawing, receipts — plus the adversarial paths that must be refused.

import (
	"chain/runtime"
	"strconv"
	"strings"
	"testing"
	"time"

	"gno.land/p/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairness"
)

var (
	alice = address("g1l9aypkr8xfvs82zeux486ddzec88ty69lue9de")
	bob   = address("g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj")
	carol = address("g1var589z07ppjsjd24ukm4uguzwdt0tw7g47cgm")
	dave  = address("g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt")
)

// t0 is a fixed wall clock for the tests: 2026-11-24T18:46:40Z.
const t0 int64 = 1795541800

const (
	secretAlice = "alice-secret-0123456789abcdef"
	secretBob   = "bob-secret-0123456789abcdef01"
	secretCarol = "carol-secret-0123456789abcdef"
	secretDave  = "dave-secret-0123456789abcdef0"
)

func resetState() {
	events = []*Event{}
	byID = map[uint64]*Event{}
	nextID = 0
	setTime(t0)
	testing.SetRealm(testing.NewUserRealm(alice))
}

func setTime(unix int64) {
	ctx := testing.GetContext()
	ctx.Time = time.Unix(unix, 0)
	testing.SetContext(ctx)
}

func as(a address) {
	testing.SetRealm(testing.NewUserRealm(a))
}

// seal computes the digest an entrant would compute locally.
func seal(eventID uint64, a address, weight int64, secret string) string {
	domain := RealmPath + "#" + strconv.FormatUint(eventID, 10)
	return fairness.Digest(domain, a.String(), weight, secret)
}

func expectPanic(t *testing.T, what string, fn func()) {
	defer func() {
		if r := recover(); r == nil {
			t.Fatalf("%s: expected a panic, none happened", what)
		}
	}()
	fn()
}

func has(s, sub string) bool {
	return strings.Index(s, sub) >= 0
}

// ---------------------------------------------------------------- the flow

func TestOpenAndReadHome(cur realm, t *testing.T) {
	resetState()
	if !has(Render(""), "No draw has been opened yet") {
		t.Fatal("empty board should invite the first draw")
	}

	id := Create(cur, "Friday raffle", "1 limited mug", 2, 5, 600, 300)
	if id != 1 {
		t.Fatalf("first event id = %d, want 1", id)
	}
	if EventCount() != 1 {
		t.Fatalf("EventCount = %d, want 1", EventCount())
	}

	e := GetEvent(id)
	if e == nil {
		t.Fatal("event not found by id")
	}
	if e.Creator != alice {
		t.Fatalf("creator = %s, want %s", e.Creator, alice)
	}
	if e.Phase(t0) != PhaseOpen {
		t.Fatalf("phase = %s, want open", e.Phase(t0))
	}
	if e.ClosesAt != t0+600 || e.RevealEndsAt != t0+900 {
		t.Fatalf("windows = %d/%d, want %d/%d", e.ClosesAt, e.RevealEndsAt, t0+600, t0+900)
	}

	home := Render("")
	if !has(home, "Friday raffle") || !has(home, "open") {
		t.Fatal("home does not list the new draw")
	}
	page := Render("event/1")
	if !has(page, "1 limited mug") || !has(page, alice.String()) {
		t.Fatal("event page misses prize or organizer")
	}
	if !has(page, "fairdrop/seal/v1|"+RealmPath+"#1|") {
		t.Fatal("event page misses the seal recipe")
	}
	if !has(Render("event/99"), "Not found") {
		t.Fatal("unknown event should 404")
	}
	if !has(Render("nope"), "Not found") {
		t.Fatal("unknown path should 404")
	}
}

func TestCreateRejectsBadParameters(cur realm, t *testing.T) {
	resetState()

	expectPanic(t, "empty title", func() { Create(cur, "  ", "mug", 1, 1, 60, 60) })
	expectPanic(t, "empty prize", func() { Create(cur, "t", "", 1, 1, 60, 60) })
	expectPanic(t, "zero winners", func() { Create(cur, "t", "p", 0, 1, 60, 60) })
	expectPanic(t, "too many winners", func() { Create(cur, "t", "p", MaxSlots+1, 1, 60, 60) })
	expectPanic(t, "zero max weight", func() { Create(cur, "t", "p", 1, 0, 60, 60) })
	expectPanic(t, "max weight over cap", func() { Create(cur, "t", "p", 1, MaxWeightCap+1, 60, 60) })
	expectPanic(t, "window too short", func() { Create(cur, "t", "p", 1, 1, 5, 60) })
	expectPanic(t, "reveal window too short", func() { Create(cur, "t", "p", 1, 1, 60, 5) })
	expectPanic(t, "window too long", func() { Create(cur, "t", "p", 1, 1, MaxWindowSeconds+1, 60) })

	if EventCount() != 0 {
		t.Fatalf("rejected creations left %d event(s) behind", EventCount())
	}
}

func TestSealAndRevealAndDraw(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Three-way raffle", "a mug", 2, 3, 600, 300)

	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)
	as(bob)
	Register(cur, id, seal(id, bob, 1, secretBob), 1)
	as(carol)
	Register(cur, id, seal(id, carol, 1, secretCarol), 1)

	e := GetEvent(id)
	if e.Entries() != 3 {
		t.Fatalf("entries = %d, want 3", e.Entries())
	}
	// Canonical order regardless of who sealed first.
	if e.Roster[0].ID != alice.String() || e.Roster[2].ID != carol.String() {
		t.Fatalf("roster not canonical: %s, %s, %s", e.Roster[0].ID, e.Roster[1].ID, e.Roster[2].ID)
	}

	// Entries are closed until the window ends.
	setTime(t0 + 601)
	if e.Phase(t0+601) != PhaseReveal {
		t.Fatalf("phase after close = %s, want reveal", e.Phase(t0+601))
	}

	as(alice)
	Reveal(cur, id, secretAlice)
	as(bob)
	Reveal(cur, id, secretBob)

	// The draw cannot be forced while a window is still open and not everyone
	// has revealed.
	setTime(t0 + 700)
	expectPanic(t, "draw before the reveal window ends", func() { Draw(cur, id) })

	as(carol)
	Reveal(cur, id, secretCarol)

	// Now every sealed ticket has revealed: the result is already determined,
	// so the draw opens without waiting.
	setTime(t0 + 701)
	Draw(cur, id)

	e = GetEvent(id)
	if e.Phase(t0+701) != PhaseDrawn {
		t.Fatalf("phase after draw = %s, want drawn", e.Phase(t0+701))
	}
	if len(e.Seed) != fairness.DigestHexLen {
		t.Fatalf("seed = %q, want a 64-char digest", e.Seed)
	}
	if e.DrawnAt != t0+701 {
		t.Fatalf("drawnAt = %d, want %d", e.DrawnAt, t0+701)
	}

	winners := e.Winners()
	if len(winners) != 2 {
		t.Fatalf("winners = %d, want 2", len(winners))
	}
	if winners[0].Rank != 1 || winners[1].Rank != 2 {
		t.Fatalf("ranks = %d/%d, want 1/2", winners[0].Rank, winners[1].Rank)
	}
	if winners[0].Entrant == winners[1].Entrant {
		t.Fatal("the same ticket won twice")
	}

	// The recorded result must be reproducible from public data alone.
	leaves := []string{
		fairness.Leaf(e.Roster[0].Commit, e.Roster[0].Secret),
		fairness.Leaf(e.Roster[1].Commit, e.Roster[1].Secret),
		fairness.Leaf(e.Roster[2].Commit, e.Roster[2].Secret),
	}
	recomputed := fairness.Seed(e.Domain(), runtime.ChainID(), id, leaves)
	if recomputed != e.Seed {
		t.Fatalf("seed not reproducible:\n got %s\nwant %s", e.Seed, recomputed)
	}
	replay := fairness.Draw(e.Seed, e.Roster, e.Slots)
	for i := 0; i < len(winners); i++ {
		if winners[i].Entrant != replay[i] {
			t.Fatalf("rank %d = %s, replay says %s", i+1, winners[i].Entrant, replay[i])
		}
	}

	// Receipts and the verify page must expose what a checker needs.
	rec := Render("event/" + strconv.FormatUint(id, 10) + "/receipt/1")
	for _, want := range []string{winners[0].Entrant, winners[0].Secret, e.Seed} {
		if !has(rec, want) {
			t.Fatalf("receipt misses %q:\n%s", want, rec)
		}
	}
	ver := Render("event/" + strconv.FormatUint(id, 10) + "/verify")
	if !has(ver, e.Seed) || !has(ver, e.Roster[0].Commit) || !has(ver, "hashlib.sha256") {
		t.Fatal("verify page incomplete")
	}
	if !has(Render("event/"+strconv.FormatUint(id, 10)), "drawn") {
		t.Fatal("event page does not show the drawn state")
	}
}

func TestDrawIsDeterministicAcrossRostersOrder(cur realm, t *testing.T) {
	// Two events, same entrants, opposite sealing order: the seeds must be
	// identical because the roster is canonicalised by address.
	resetState()
	a := Create(cur, "A", "mug", 1, 1, 600, 300)
	b := Create(cur, "B", "mug", 1, 1, 600, 300)

	as(carol)
	Register(cur, a, seal(a, carol, 1, secretCarol), 1)
	as(alice)
	Register(cur, a, seal(a, alice, 1, secretAlice), 1)
	as(bob)
	Register(cur, a, seal(a, bob, 1, secretBob), 1)

	as(bob)
	Register(cur, b, seal(b, bob, 1, secretBob), 1)
	as(alice)
	Register(cur, b, seal(b, alice, 1, secretAlice), 1)
	as(carol)
	Register(cur, b, seal(b, carol, 1, secretCarol), 1)

	setTime(t0 + 601)
	for _, who := range []address{alice, bob, carol} {
		as(who)
		s := secretAlice
		if who == bob {
			s = secretBob
		}
		if who == carol {
			s = secretCarol
		}
		Reveal(cur, a, s)
		Reveal(cur, b, s)
	}
	setTime(t0 + 901)
	Draw(cur, a)
	Draw(cur, b)

	ea, eb := GetEvent(a), GetEvent(b)
	if ea.Seed == eb.Seed {
		t.Fatal("different events folded the same seed; event id must be part of the fold")
	}
	// Same roster order in both, so the relative draw must agree (the seeds
	// differ only by event id, so compare roster order instead).
	if ea.Roster[0].ID != eb.Roster[0].ID || ea.Roster[2].ID != eb.Roster[2].ID {
		t.Fatal("canonical order depends on sealing order")
	}
}

// ------------------------------------------------------------- adversarial

func TestOneTicketPerAddress(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Duplicate test", "mug", 1, 1, 600, 300)

	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)
	expectPanic(t, "second ticket from the same address", func() {
		Register(cur, id, seal(id, alice, 1, secretBob), 1)
	})
	if GetEvent(id).Entries() != 1 {
		t.Fatal("duplicate attempt changed the roster")
	}
}

func TestRegisterRefusedAfterClose(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Latecomer", "mug", 1, 1, 600, 300)

	setTime(t0 + 601)
	as(alice)
	expectPanic(t, "seal after entries closed", func() {
		Register(cur, id, seal(id, alice, 1, secretAlice), 1)
	})
}

func TestBadCommitRefused(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Bad seal", "mug", 1, 1, 600, 300)
	as(alice)

	expectPanic(t, "short commit", func() { Register(cur, id, "abc", 1) })
	expectPanic(t, "non-hex commit", func() {
		Register(cur, id, strings.Repeat("z", 64), 1)
	})
}

func TestRevealMustOpenOwnSeal(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Wrong secret", "mug", 1, 1, 600, 300)

	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)
	as(bob)
	Register(cur, id, seal(id, bob, 1, secretBob), 1)

	// Revealing before the window opens is refused.
	expectPanic(t, "reveal while entries are open", func() {
		as(alice)
		Reveal(cur, id, secretAlice)
	})

	setTime(t0 + 601)

	// Alice cannot open Bob's seal, nor her own with the wrong secret.
	as(alice)
	expectPanic(t, "someone else's secret", func() { Reveal(cur, id, secretBob) })
	expectPanic(t, "wrong secret", func() { Reveal(cur, id, secretAlice+"x") })

	Reveal(cur, id, secretAlice)
	expectPanic(t, "double reveal", func() { Reveal(cur, id, secretAlice) })

	// Bob never registered a secret he can reveal wrongly; Carol never sealed.
	as(carol)
	expectPanic(t, "reveal without a ticket", func() { Reveal(cur, id, secretCarol) })
}

func TestUnrevealedTicketForfeitsAndDoesNotWin(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Forfeit", "mug", 1, 1, 600, 300)

	for _, who := range []address{alice, bob, carol} {
		as(who)
		s := secretAlice
		if who == bob {
			s = secretBob
		}
		if who == carol {
			s = secretCarol
		}
		Register(cur, id, seal(id, who, 1, s), 1)
	}

	setTime(t0 + 601)
	as(alice)
	Reveal(cur, id, secretAlice)
	setTime(t0 + 901)
	Draw(cur, id)

	e := GetEvent(id)
	winners := e.Winners()
	if len(winners) != 1 {
		t.Fatalf("winners = %d, want 1", len(winners))
	}
	if winners[0].Entrant != alice.String() {
		t.Fatalf("winner = %s, want the only revealed ticket %s", winners[0].Entrant, alice)
	}
	if !has(Render("event/1"), "forfeited") {
		t.Fatal("event page does not mark the forfeited tickets")
	}
	// The seed folds only the revealed leaf, so it differs from a fold that
	// would have included the forfeited seals.
	forfeited := fairness.Seed(e.Domain(), runtime.ChainID(), id, []string{
		fairness.Leaf(e.Roster[0].Commit, secretAlice),
		fairness.Leaf(e.Roster[1].Commit, secretBob),
	})
	if e.Seed == forfeited {
		t.Fatal("forfeited seals leaked into the seed")
	}
}

func TestNobodyRevealsSettlesWithNoWinner(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Silent draw", "mug", 1, 1, 600, 300)
	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)

	setTime(t0 + 901)
	Draw(cur, id)

	e := GetEvent(id)
	if len(e.Winners()) != 0 {
		t.Fatal("a draw with no reveal produced a winner")
	}
	if e.Seed == "" {
		t.Fatal("draw did not record a seed")
	}
	if !has(Render("event/1"), "nobody revealed") {
		t.Fatal("event page should explain the empty result")
	}
}

func TestVouchGrantsWeightAndOnlyBeforeSealing(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Weighted draw", "mug", 1, 5, 600, 300)

	// Only the organizer may vouch.
	as(bob)
	expectPanic(t, "vouch by a stranger", func() { Vouch(cur, id, carol.String(), 3) })

	as(alice)
	Vouch(cur, id, carol.String(), 3)
	expectPanic(t, "vouch above the event cap", func() { Vouch(cur, id, bob.String(), 6) })
	expectPanic(t, "vouch for an invalid address", func() { Vouch(cur, id, "g1nope", 2) })

	// Carol may seal at her vouch or below, not above.
	as(carol)
	expectPanic(t, "weight above vouch", func() {
		Register(cur, id, seal(id, carol, 4, secretCarol), 4)
	})
	Register(cur, id, seal(id, carol, 3, secretCarol), 3)

	// Weight is sealed in: vouching after the seal cannot rewrite it.
	as(alice)
	expectPanic(t, "vouch after sealing", func() { Vouch(cur, id, carol.String(), 5) })

	// An unvouched address cannot claim more than one ticket.
	as(bob)
	expectPanic(t, "unvouched weight 2", func() {
		Register(cur, id, seal(id, bob, 2, secretBob), 2)
	})
	Register(cur, id, seal(id, bob, 1, secretBob), 1)

	roster := GetEvent(id).Roster
	at := fairness.Find(roster, carol.String())
	if at < 0 || roster[at].Weight != 3 {
		t.Fatalf("carol weight = %d, want 3", roster[at].Weight)
	}

	// A sealed weight cannot be replayed at another weight by the same address.
	as(carol)
	expectPanic(t, "reveal at a different weight", func() {
		setTime(t0 + 601)
		Reveal(cur, id, secretCarol)
	})
}

func TestWeightedEventFavoursTheHeavyTicket(cur realm, t *testing.T) {
	// One event with a heavy ticket is a single sample, so this asserts the
	// plumbing (weight carried into the draw), not the distribution — that is
	// covered by the package's own statistical tests.
	resetState()
	id := Create(cur, "Heavy", "mug", 1, 10, 600, 300)

	as(alice)
	Vouch(cur, id, alice.String(), 10)
	Register(cur, id, seal(id, alice, 10, secretAlice), 10)
	as(bob)
	Register(cur, id, seal(id, bob, 1, secretBob), 1)

	setTime(t0 + 601)
	as(alice)
	Reveal(cur, id, secretAlice)
	as(bob)
	Reveal(cur, id, secretBob)

	setTime(t0 + 901)
	Draw(cur, id)

	e := GetEvent(id)
	if total := fairness.TotalWeight(e.Roster); total != 11 {
		t.Fatalf("total weight = %d, want 11", total)
	}
	if len(e.Winners()) != 1 {
		t.Fatalf("winners = %d, want 1", len(e.Winners()))
	}
}

func TestDrawTwiceRefused(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Once", "mug", 1, 1, 600, 300)
	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)
	setTime(t0 + 901)
	Draw(cur, id)
	expectPanic(t, "second draw", func() { Draw(cur, id) })
}

func TestCancel(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Cancelled", "mug", 1, 1, 600, 300)

	as(bob)
	expectPanic(t, "cancel by a stranger", func() { Cancel(cur, id) })

	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)
	Cancel(cur, id)

	e := GetEvent(id)
	if e.Phase(t0) != PhaseCancelled {
		t.Fatalf("phase = %s, want cancelled", e.Phase(t0))
	}
	as(bob)
	expectPanic(t, "seal into a cancelled draw", func() {
		Register(cur, id, seal(id, bob, 1, secretBob), 1)
	})
	expectPanic(t, "draw a cancelled event", func() { Draw(cur, id) })
	expectPanic(t, "cancel twice", func() { as(alice); Cancel(cur, id) })
	if !has(Render("event/1"), "cancelled") {
		t.Fatal("event page does not show the cancellation")
	}

	// An event cannot be cancelled once entries have closed.
	other := Create(cur, "Too late", "mug", 1, 1, 600, 300)
	setTime(t0 + 601)
	expectPanic(t, "cancel after close", func() { Cancel(cur, other) })
}

func TestUnknownEventPanics(cur realm, t *testing.T) {
	resetState()
	as(alice)
	expectPanic(t, "register on unknown event", func() {
		Register(cur, 42, strings.Repeat("a", 64), 1)
	})
	expectPanic(t, "reveal on unknown event", func() { Reveal(cur, 42, secretAlice) })
	expectPanic(t, "draw on unknown event", func() { Draw(cur, 42) })
	expectPanic(t, "vouch on unknown event", func() { Vouch(cur, 42, alice.String(), 1) })
}

func TestReplayAcrossEventsRefused(cur realm, t *testing.T) {
	// A seal made for event 1 must not open a ticket in event 2, even from the
	// same address at the same weight with the same secret.
	resetState()
	a := Create(cur, "One", "mug", 1, 1, 600, 300)
	b := Create(cur, "Two", "mug", 1, 1, 600, 300)

	as(alice)
	Register(cur, a, seal(a, alice, 1, secretAlice), 1)
	Register(cur, b, seal(a, alice, 1, secretAlice), 1) // seal from event 1

	setTime(t0 + 601)
	expectPanic(t, "cross-event reveal", func() { Reveal(cur, b, secretAlice) })
	Reveal(cur, a, secretAlice)
}

func TestRenderedLinksAreGnowebPaths(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "Links", "mug", 1, 1, 600, 300)
	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)

	// gnoweb drops the chain domain: a link must read /r/<path>:<subpath>,
	// never /gno.land/r/...
	for _, page := range []string{Render(""), Render("event/1"), Render("create"), Render("nope")} {
		if has(page, "](/gno.land/") {
			t.Fatalf("link keeps the chain domain:\n%s", page)
		}
	}
	if !has(Render("event/1"), "]("+gnowebURL(RealmPath)+")") && !has(Render("event/1"), gnowebURL(RealmPath)) {
		t.Fatal("event page does not link back to the board")
	}
	if has(Render("create"), "](/gno.land/") {
		t.Fatal("create page link keeps the chain domain")
	}
}

func TestRenderEscapesTableContent(cur realm, t *testing.T) {
	resetState()
	Create(cur, "pipe | title", "prize | with pipe", 1, 1, 600, 300)
	home := Render("")
	if !has(home, "pipe \\| title") {
		t.Fatal("home table did not escape a pipe in the title")
	}
	// The heading keeps the title verbatim; only table cells need escaping.
	if !has(Render("event/1"), "pipe | title") {
		t.Fatal("event heading lost the title")
	}
}
