package fairness

import (
	"strings"
	"testing"
)

const (
	testDomain = "onyx-1/gno.land/r/example/fairdrop#1"
	testSecret = "s3cret-0123456789abcdef"
	testAlice  = "g1l9aypkr8xfvs82zeux486ddzec88ty69lue9de"
	testBob    = "g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj"
)

func TestDigestIsStableAndSensitive(t *testing.T) {
	d := Digest(testDomain, testAlice, 3, testSecret)
	if !IsDigest(d) {
		t.Fatalf("digest is not a well-formed hex digest: %q", d)
	}
	if d != Digest(testDomain, testAlice, 3, testSecret) {
		t.Fatal("digest is not deterministic")
	}
	if d == Digest(testDomain, testAlice, 2, testSecret) {
		t.Fatal("digest ignores weight")
	}
	if d == Digest(testDomain, testBob, 3, testSecret) {
		t.Fatal("digest ignores entrant")
	}
	if d == Digest(testDomain, testAlice, 3, testSecret+"x") {
		t.Fatal("digest ignores secret")
	}
	if d == Digest("other-domain", testAlice, 3, testSecret) {
		t.Fatal("digest ignores domain")
	}
}

func TestCanonicalShape(t *testing.T) {
	c := Canonical(testDomain, testAlice, 7, testSecret)
	want := SealDomain + "|" + testDomain + "|" + testAlice + "|7|" + testSecret
	if c != want {
		t.Fatalf("canonical = %q, want %q", c, want)
	}
}

func TestVerifySeal(t *testing.T) {
	d := Digest(testDomain, testAlice, 1, testSecret)

	if !VerifySeal(d, testDomain, testAlice, 1, testSecret) {
		t.Fatal("honest reveal rejected")
	}
	// Wallets and humans paste digests; case and surrounding space must not
	// decide whether a reveal is accepted.
	if !VerifySeal(strings.ToUpper(d), testDomain, testAlice, 1, testSecret) {
		t.Fatal("upper-case digest rejected")
	}
	if VerifySeal(d, testDomain, testAlice, 2, testSecret) {
		t.Fatal("reveal accepted at a different weight")
	}
	if VerifySeal(d, testDomain, testBob, 1, testSecret) {
		t.Fatal("reveal accepted for a different entrant")
	}
	if VerifySeal(d, testDomain, testAlice, 1, testSecret+"!") {
		t.Fatal("reveal accepted with a different secret")
	}
	if VerifySeal("", testDomain, testAlice, 1, testSecret) {
		t.Fatal("empty seal accepted")
	}
}

func TestIsDigest(t *testing.T) {
	cases := []struct {
		in   string
		want bool
	}{
		{strings.Repeat("0", 64), true},
		{strings.Repeat("a", 64), true},
		{strings.Repeat("A", 64), false},
		{strings.Repeat("g", 64), false},
		{strings.Repeat("0", 63), false},
		{strings.Repeat("0", 65), false},
		{"", false},
		{"0x" + strings.Repeat("0", 62), false},
	}
	for _, c := range cases {
		if got := IsDigest(c.in); got != c.want {
			t.Fatalf("IsDigest(%q) = %v, want %v", c.in, got, c.want)
		}
	}
}

func TestValidSecret(t *testing.T) {
	cases := []struct {
		in   string
		want bool
	}{
		{testSecret, true},
		{strings.Repeat("a", MinSecretLen), true},
		{strings.Repeat("a", MinSecretLen-1), false},
		{strings.Repeat("a", MaxSecretLen), true},
		{strings.Repeat("a", MaxSecretLen+1), false},
		{"has space inside-0123456789", false},
		{"short", false},
		{"", false},
	}
	for _, c := range cases {
		if got := ValidSecret(c.in); got != c.want {
			t.Fatalf("ValidSecret(%q) = %v, want %v", c.in, got, c.want)
		}
	}
}

func TestSeedFold(t *testing.T) {
	leaves := []string{
		Leaf("aa" + strings.Repeat("0", 62), "secret-one-0123456789"),
		Leaf("bb" + strings.Repeat("0", 62), "secret-two-0123456789"),
	}
	s1 := Seed(testDomain, "onyx-1", 1, leaves)
	if !IsDigest(s1) {
		t.Fatalf("seed is not a digest: %q", s1)
	}
	if s1 != Seed(testDomain, "onyx-1", 1, leaves) {
		t.Fatal("seed is not deterministic")
	}

	// Every input of the fold has to move the seed.
	if s1 == Seed("other", "onyx-1", 1, leaves) {
		t.Fatal("seed ignores domain")
	}
	if s1 == Seed(testDomain, "gnoland-1", 1, leaves) {
		t.Fatal("seed ignores chain id")
	}
	if s1 == Seed(testDomain, "onyx-1", 2, leaves) {
		t.Fatal("seed ignores event id")
	}
	if s1 == Seed(testDomain, "onyx-1", 1, leaves[1:]) {
		t.Fatal("seed ignores a missing leaf")
	}

	// Leaf order is part of the fold: the realm folds in canonical order, so
	// two orderings must not collide.
	swapped := []string{leaves[1], leaves[0]}
	if s1 == Seed(testDomain, "onyx-1", 1, swapped) {
		t.Fatal("seed ignores leaf order")
	}

	// An empty fold is still a well-formed seed (an event where nobody
	// revealed), and it stays distinct from any non-empty fold.
	empty := Seed(testDomain, "onyx-1", 1, []string{})
	if !IsDigest(empty) || empty == s1 {
		t.Fatal("empty fold not handled")
	}
}
