package fairness

// Property and golden-vector tests for the draw engine.
//
// These do not test one happy path: they take the two things a verifier
// re-implementation depends on — the exact byte stream and the invariants of
// a draw — and pin them over many inputs.

import (
	"strconv"
	"testing"
)

// TestStreamGoldenVector pins the byte stream to values computed independently
// from the written spec (sha256(seed + "|" + counter), 8 bytes big-endian, 32
// bytes per block, rejection-sampled Below). scripts/verify.py and the browser
// page implement the same spec; if this test changes, both of them break too.
func TestStreamGoldenVector(t *testing.T) {
	const seed = "65be7f45ab44a8f7f23f90194c64d8b793f90218688a8b42e926d0d6a61e546e"

	wantU := []uint64{
		2666176889815981314,
		7995277847433515628,
		17298481533969013051,
		14518479456266172151,
	}
	wantBelow := []uint64{346961, 303381, 486754}
	wantBelow7 := []uint64{6, 3, 1, 6, 6}

	s := NewStream(seed)
	for i := 0; i < len(wantU); i++ {
		if got := s.Uint64(); got != wantU[i] {
			t.Fatalf("Uint64 #%d = %d, want %d", i, got, wantU[i])
		}
	}
	for i := 0; i < len(wantBelow); i++ {
		if got := s.Below(1000000); got != wantBelow[i] {
			t.Fatalf("Below(1000000) #%d = %d, want %d", i, got, wantBelow[i])
		}
	}
	for i := 0; i < len(wantBelow7); i++ {
		if got := s.Below(7); got != wantBelow7[i] {
			t.Fatalf("Below(7) #%d = %d, want %d", i, got, wantBelow7[i])
		}
	}
}

// lcg is a small deterministic generator so the fuzz loops below are
// reproducible: same run, same rosters, on every machine and every chain.
type lcg struct{ x uint64 }

func (r *lcg) next() uint64 {
	r.x = r.x*6364136223846793005 + 1442695040888963407
	return r.x >> 17
}

func (r *lcg) below(n uint64) uint64 { return r.next() % n }

func syntheticRoster(r *lcg, n int) []Ticket {
	roster := []Ticket{}
	for i := 0; i < n; i++ {
		// ids are unique, unsorted on purpose: Insert must order them.
		id := "g1" + strconv.FormatUint(100000+r.below(900000), 10)
		weight := r.below(5) + 1
		var err error
		roster, err = Insert(roster, Ticket{ID: id, Weight: weight, Commit: "c" + id})
		if err != nil {
			continue // duplicate id from the generator: skip it
		}
	}
	return roster
}

// TestDrawInvariantsOverRandomRosters is the property test: whatever the roster
// and whatever k, a draw returns distinct ids that all came from the roster, in
// a count of min(k, len), and returns the same list every time.
func TestDrawInvariantsOverRandomRosters(t *testing.T) {
	r := &lcg{x: 20261125}
	checked := 0
	for round := 0; round < 300; round++ {
		n := int(r.below(12)) + 1
		roster := syntheticRoster(r, n)
		if len(roster) == 0 {
			continue
		}
		k := int(r.below(uint64(len(roster))+3)) - 1 // -1 .. len+1, so k can be 0 or too large
		seed := "seed-" + strconv.FormatUint(r.next(), 16)

		got := Draw(seed, roster, k)
		want := k
		if want > len(roster) {
			want = len(roster)
		}
		if want < 0 {
			want = 0
		}
		if len(got) != want {
			t.Fatalf("round %d: draw returned %d winners, want %d (n=%d k=%d)", round, len(got), want, len(roster), k)
		}

		seen := map[string]bool{}
		inRoster := map[string]uint64{}
		for _, tk := range roster {
			inRoster[tk.ID] = tk.Weight
		}
		for _, id := range got {
			if seen[id] {
				t.Fatalf("round %d: winner %s drawn twice", round, id)
			}
			seen[id] = true
			w, ok := inRoster[id]
			if !ok {
				t.Fatalf("round %d: winner %s is not on the roster", round, id)
			}
			if w == 0 {
				t.Fatalf("round %d: zero-weight ticket %s won", round, id)
			}
		}

		again := Draw(seed, roster, k)
		if len(again) != len(got) {
			t.Fatalf("round %d: second draw differs in length", round)
		}
		for i := range got {
			if again[i] != got[i] {
				t.Fatalf("round %d: draw is not deterministic at position %d", round, i)
			}
		}
		checked++
	}
	if checked < 250 {
		t.Fatalf("only %d rosters were actually checked", checked)
	}
}

// TestDrawSkipsZeroWeightTickets feeds Draw a roster a realm would never build
// (a zero weight describes a ticket that cannot win) and checks the engine
// still never returns it, even when it is the only one left over.
func TestDrawSkipsZeroWeightTickets(t *testing.T) {
	roster := []Ticket{
		{ID: "a", Weight: 1, Commit: "ca"},
		{ID: "b", Weight: 0, Commit: "cb"},
		{ID: "c", Weight: 4, Commit: "cc"},
		{ID: "d", Weight: 0, Commit: "cd"},
	}
	for i := 0; i < 500; i++ {
		seed := "s" + strconv.Itoa(i)
		got := Draw(seed, roster, 4)
		if len(got) != 2 {
			t.Fatalf("draw returned %d winners, want 2 (only two positive weights)", len(got))
		}
		for _, id := range got {
			if id == "b" || id == "d" {
				t.Fatalf("zero-weight ticket %s won", id)
			}
		}
	}
}

// TestBelowIsUniformOverManyDraws is the cheap statistical check: 20,000 values
// from Below(10) must land in every bucket, each within 1 % of its share.
// (TestDrawUniformity checks what a *draw* returns; this checks the primitive.)
func TestBelowIsUniformOverManyDraws(t *testing.T) {
	const bucket, samples = 10, 20000
	s := NewStream("below-uniformity-seed")
	counts := make([]int, bucket)
	for i := 0; i < samples; i++ {
		counts[s.Below(bucket)]++
	}
	low, high := samples/bucket*9/10, samples/bucket*11/10
	for i, c := range counts {
		if c < low || c > high {
			t.Fatalf("bucket %d got %d values, want between %d and %d", i, c, low, high)
		}
	}
}

// TestInsertKeepsOrderUnderLoad inserts 200 tickets in scrambled order and then
// checks every one of them is found by Find at its canonical position.
func TestInsertKeepsOrderUnderLoad(t *testing.T) {
	r := &lcg{x: 7}
	roster := []Ticket{}
	for i := 0; i < 200; i++ {
		roster = append(roster, Ticket{ID: "id" + strconv.Itoa(int(r.below(100000))), Weight: 1})
	}
	// Keep only unique ids, then insert them in the scrambled order.
	seen := map[string]bool{}
	final := []Ticket{}
	for _, tk := range roster {
		if seen[tk.ID] {
			continue
		}
		seen[tk.ID] = true
		var err error
		final, err = Insert(final, tk)
		if err != nil {
			t.Fatalf("insert %s: %v", tk.ID, err)
		}
	}
	if len(final) < 100 {
		t.Fatalf("only %d unique ids generated", len(final))
	}
	for i := 1; i < len(final); i++ {
		if !(final[i-1].ID < final[i].ID) {
			t.Fatalf("roster not in ascending order at %d: %s then %s", i, final[i-1].ID, final[i].ID)
		}
	}
	for i, tk := range final {
		if got := Find(final, tk.ID); got != i {
			t.Fatalf("Find(%s) = %d, want %d", tk.ID, got, i)
		}
	}
	// A duplicate of an existing id must be refused wherever it sits.
	for _, id := range []string{final[0].ID, final[len(final)/2].ID, final[len(final)-1].ID} {
		if _, err := Insert(final, Ticket{ID: id, Weight: 1}); err == nil {
			t.Fatalf("duplicate %s was accepted", id)
		}
	}
}
