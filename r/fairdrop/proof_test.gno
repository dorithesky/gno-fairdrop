package fairdrop

// Tests for the two things an outside checker reads: the lifecycle clock that
// decides which phase a page shows, and Proof(), the JSON a verifier (or the
// browser page) recomputes the result from. Both are part of the public API
// now, so a change to either should fail here.

import (
	"chain/runtime"
	"strconv"
	"strings"
	"testing"
)

// TestPhaseFollowsBlockTime walks the whole timeline of one draw: open, reveal,
// drawable, drawn — and checks the cancelled branch on a second draw. Every
// deadline is compared at the second before and the second of the boundary.
func TestPhaseFollowsBlockTime(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "phase walk", "a mug", 1, 3, 600, 300) // entries 600s, reveal 300s
	e := GetEvent(id)

	cases := []struct {
		at   int64
		want string
		note string
	}{
		{t0, PhaseOpen, "at creation"},
		{t0 + 599, PhaseOpen, "one second before entries close"},
		{t0 + 600, PhaseReveal, "the second entries close"},
		{t0 + 899, PhaseReveal, "one second before reveals end"},
		{t0 + 900, PhaseDrawable, "the second reveals end"},
		{t0 + 86400, PhaseDrawable, "a day later, still waiting for a draw"},
	}
	for _, c := range cases {
		if got := e.Phase(c.at); got != c.want {
			t.Fatalf("%s (t+%d): phase = %s, want %s", c.note, c.at-t0, got, c.want)
		}
	}

	// A drawn event stays drawn whatever the clock says.
	e.Seed = strings.Repeat("ab", 32)
	if e.Phase(t0) != PhaseDrawn || e.Phase(t0+99999) != PhaseDrawn {
		t.Fatal("an event with a seed must report drawn at every time")
	}

	// Cancel wins over everything else: a cancelled draw is never open again.
	other := GetEvent(Create(cur, "cancelled", "a mug", 1, 3, 600, 300))
	other.Cancelled = true
	if other.Phase(t0) != PhaseCancelled || other.Phase(t0+99999) != PhaseCancelled {
		t.Fatal("a cancelled event must report cancelled at every time")
	}
}

// TestProofDescribesOneTicketPerRow checks that Proof() is a faithful JSON view
// of the state a verifier needs: one entrant object per ticket, in canonical
// order, with the weight, seal, secret and rank the chain holds.
func TestProofDescribesOneTicketPerRow(cur realm, t *testing.T) {
	resetState()
	id := Create(cur, "proof shape", "a mug", 1, 5, 600, 300)

	as(alice)
	Register(cur, id, seal(id, alice, 1, secretAlice), 1)
	as(bob)
	Register(cur, id, seal(id, bob, 1, secretBob), 1)
	as(carol)
	Register(cur, id, seal(id, carol, 1, secretCarol), 1)

	// Before the draw: three entrants, no secrets, no seed.
	before := Proof(id)
	if n := strings.Count(before, `"address":"`); n != 3 {
		t.Fatalf("proof lists %d entrants before the draw, want 3:\n%s", n, before)
	}
	if !has(before, `"seed":""`) {
		t.Fatalf("an undrawn proof must carry an empty seed:\n%s", before)
	}
	if !has(before, `"slots":1`) {
		t.Fatalf("proof does not carry the slot count:\n%s", before)
	}

	setTime(t0 + 601)
	as(alice)
	Reveal(cur, id, secretAlice)
	as(bob)
	Reveal(cur, id, secretBob)
	as(carol)
	Reveal(cur, id, secretCarol)
	Draw(cur, id)

	e := GetEvent(id)
	after := Proof(id)
	if n := strings.Count(after, `"address":"`); n != 3 {
		t.Fatalf("proof lists %d entrants after the draw, want 3:\n%s", n, after)
	}
	if !has(after, `"seed":"`+e.Seed+`"`) {
		t.Fatalf("proof does not carry the seed:\n%s", after)
	}
	if !has(after, `"chain_id":"`+runtime.ChainID()+`"`) {
		t.Fatalf("proof does not carry the chain id:\n%s", after)
	}
	if !has(after, `"domain":"`+RealmPath+"#"+strconv.FormatUint(id, 10)+`"`) {
		t.Fatalf("proof does not carry the domain:\n%s", after)
	}
	// Every ticket's seal and secret appear, and exactly one rank 1.
	for _, tk := range e.Roster {
		if !has(after, tk.Commit) {
			t.Fatalf("proof misses the seal of %s:\n%s", tk.ID, after)
		}
		if !has(after, tk.Secret) {
			t.Fatalf("proof misses the secret of %s:\n%s", tk.ID, after)
		}
	}
	if n := strings.Count(after, `"rank":1`); n != 1 {
		t.Fatalf("proof has %d tickets at rank 1, want exactly 1:\n%s", n, after)
	}
	if n := strings.Count(after, `"rank":0`); n != 2 {
		t.Fatalf("proof has %d tickets at rank 0, want 2:\n%s", n, after)
	}
	// Proof must be one flat object with balanced braces (a checker parses it
	// with a strict JSON parser, so a stray quote would break it).
	if strings.Count(after, "{") != strings.Count(after, "}") {
		t.Fatalf("proof braces are unbalanced:\n%s", after)
	}
	if has(after, "\n") || has(after, "\r") {
		t.Fatalf("proof contains a newline, which no ticket value may introduce:\n%s", after)
	}
}
