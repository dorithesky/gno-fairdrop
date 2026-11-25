package fairness

import (
	"strconv"
	"testing"
)

// roster builds tickets with ids "e00".."eNN" and the given weights.
func roster(weights ...uint64) []Ticket {
	out := make([]Ticket, 0, len(weights))
	for i := 0; i < len(weights); i++ {
		out = append(out, Ticket{
			ID:     "e" + twoDigits(i),
			Weight: weights[i],
			Commit: Digest(testDomain, "e"+twoDigits(i), int64(weights[i]), testSecret),
		})
	}
	return out
}

func twoDigits(i int) string {
	if i < 10 {
		return "0" + strconv.Itoa(i)
	}
	return strconv.Itoa(i)
}

func TestInsertKeepsCanonicalOrderAndRejectsDuplicates(t *testing.T) {
	var r []Ticket

	r, err := Insert(r, Ticket{ID: "c", Weight: 1})
	if err != nil {
		t.Fatalf("insert c: %v", err)
	}
	r, err = Insert(r, Ticket{ID: "a", Weight: 1})
	if err != nil {
		t.Fatalf("insert a: %v", err)
	}
	r, err = Insert(r, Ticket{ID: "b", Weight: 1})
	if err != nil {
		t.Fatalf("insert b: %v", err)
	}

	want := "abc"
	for i := 0; i < len(r); i++ {
		if r[i].ID != string(want[i]) {
			t.Fatalf("roster not canonical: %v", ids(r))
		}
	}

	if _, err = Insert(r, Ticket{ID: "b", Weight: 5}); err == nil {
		t.Fatal("duplicate entrant accepted")
	}
	if _, err = Insert(r, Ticket{ID: "", Weight: 1}); err == nil {
		t.Fatal("empty id accepted")
	}
	if _, err = Insert(r, Ticket{ID: "d", Weight: 0}); err == nil {
		t.Fatal("zero weight accepted")
	}
	if len(r) != 3 {
		t.Fatalf("roster grew on rejected insert: %v", ids(r))
	}
}

func TestFind(t *testing.T) {
	r := roster(1, 1, 1)
	for i := 0; i < len(r); i++ {
		if got := Find(r, r[i].ID); got != i {
			t.Fatalf("Find(%q) = %d, want %d", r[i].ID, got, i)
		}
	}
	if got := Find(r, "zzz"); got != -1 {
		t.Fatalf("Find(unknown) = %d, want -1", got)
	}
	if got := Find(nil, "e00"); got != -1 {
		t.Fatalf("Find(empty roster) = %d, want -1", got)
	}
}

func TestDrawIsDeterministicAndDistinctAndComplete(t *testing.T) {
	r := roster(1, 1, 1, 1, 1, 1)
	seed := Seed(testDomain, "onyx-1", 7, []string{"x"})

	a := Draw(seed, r, 3)
	b := Draw(seed, r, 3)
	if len(a) != 3 || len(b) != 3 {
		t.Fatalf("wrong winner count: %v / %v", a, b)
	}
	for i := 0; i < len(a); i++ {
		if a[i] != b[i] {
			t.Fatalf("draw is not deterministic: %v vs %v", a, b)
		}
	}

	seen := map[string]bool{}
	for _, id := range a {
		if seen[id] {
			t.Fatalf("winner drawn twice: %v", a)
		}
		seen[id] = true
	}

	// A different seed must move the result (6 tickets, 3 winners: the chance
	// of a collision is 1/20, so a fixed failing pair would be a real bug).
	if sameOrder(Draw(Seed(testDomain, "onyx-1", 8, []string{"x"}), r, 3), a) {
		t.Fatalf("draw ignores the seed: %v", a)
	}
}

func TestDrawEdgeCases(t *testing.T) {
	r := roster(1, 1, 1)

	if got := Draw("seed", r, 0); len(got) != 0 {
		t.Fatalf("k=0 drew %v", got)
	}
	if got := Draw("seed", r, -1); len(got) != 0 {
		t.Fatalf("k=-1 drew %v", got)
	}
	if got := Draw("seed", nil, 2); len(got) != 0 {
		t.Fatalf("empty roster drew %v", got)
	}
	// k larger than the roster: everyone wins, once.
	all := Draw("seed", r, 10)
	if len(all) != 3 {
		t.Fatalf("k>n drew %v", all)
	}
	seen := map[string]bool{}
	for _, id := range all {
		if seen[id] {
			t.Fatalf("k>n repeated a winner: %v", all)
		}
		seen[id] = true
	}
	// All-zero weights: nobody can win.
	if got := Draw("seed", roster(0, 0), 1); len(got) != 0 {
		t.Fatalf("zero weights drew %v", got)
	}
}

func TestDrawRespectsWeights(t *testing.T) {
	// One ticket with 9/10 of the weight against one with 1/10: over many
	// seeds the heavy ticket must win about nine times in ten.
	heavy := []Ticket{
		{ID: "heavy", Weight: 90},
		{ID: "light", Weight: 10},
	}
	heavyWins := 0
	const rounds = 2000
	for i := 0; i < rounds; i++ {
		seed := Seed(testDomain, "onyx-1", uint64(i+1), []string{"w"})
		w := Draw(seed, heavy, 1)
		if w[0] == "heavy" {
			heavyWins++
		}
	}
	// 90% ± 3% is far outside sampling noise for 2000 rounds (sd ≈ 0.7%).
	if heavyWins < 1740 || heavyWins > 1860 {
		t.Fatalf("weighted draw skewed: heavy won %d/%d", heavyWins, rounds)
	}
}

func TestDrawUniformity(t *testing.T) {
	// Equal weights must give equal shares: each of 4 tickets should win
	// about 25% of single-winner draws.
	r := roster(1, 1, 1, 1)
	counts := map[string]int{}
	const rounds = 4000
	for i := 0; i < rounds; i++ {
		seed := Seed(testDomain, "onyx-1", uint64(i+1), []string{"u"})
		counts[Draw(seed, r, 1)[0]]++
	}
	for _, tk := range r {
		share := float64(counts[tk.ID]) / float64(rounds)
		if share < 0.21 || share > 0.29 {
			t.Fatalf("ticket %s won %.3f of %d draws (want ~0.25)", tk.ID, share, rounds)
		}
	}
}

func TestBelowNoZeroDiv(t *testing.T) {
	defer func() {
		if recover() == nil {
			t.Fatal("Below(0) did not panic")
		}
	}()
	NewStream("s").Below(0)
}

func TestTotalWeight(t *testing.T) {
	if got := TotalWeight(roster(1, 2, 3)); got != 6 {
		t.Fatalf("TotalWeight = %d, want 6", got)
	}
	if got := TotalWeight(nil); got != 0 {
		t.Fatalf("TotalWeight(nil) = %d, want 0", got)
	}
}

func ids(r []Ticket) string {
	out := ""
	for i := 0; i < len(r); i++ {
		out += r[i].ID + " "
	}
	return out
}

func sameOrder(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := 0; i < len(a); i++ {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}
