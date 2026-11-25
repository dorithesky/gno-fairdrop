#!/bin/sh
# Run the whole FairDrop lifecycle on a throwaway local chain:
# deploy, open a draw, seal four tickets, reveal three, draw, verify.
#
#   scripts/demo-local.sh
#
# Needs `gno`, `gnodev`, `gnokey` and `gnomcp` on PATH. Everything it creates
# lives in a temp directory and is thrown away when the node stops.
set -eu
cd "$(dirname "$0")/.."
ROOT=$(pwd)

WORK=${WORK:-/tmp/fairdrop-demo}
RPC=http://127.0.0.1:26657
WEB=http://127.0.0.1:8888
REALM=gno.land/r/g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt/fairdrop
PW="$WORK/pw"
LOG="$WORK/gnodev.log"

rm -rf "$WORK"
mkdir -p "$WORK/keys" "$WORK/ws"
: > "$WORK/ws/gnowork.toml"
printf '\n' > "$PW"

echo "== four local accounts"
for k in alice bob carol dave; do
  gnokey add -home "$WORK/keys" -insecure-password-stdin -nobackup "$k" < "$PW" > /dev/null 2>&1
done
gnokey list -home "$WORK/keys" -insecure-password-stdin < "$PW" | sed 's/pub: .*//'

echo
echo "== local node"
gnodev local -C "$WORK/ws" -home "$WORK/keys" -no-examples -empty-blocks=true \
  -add-account alice=900000000ugnot -add-account bob=900000000ugnot \
  -add-account carol=900000000ugnot -add-account dave=900000000ugnot \
  > "$LOG" 2>&1 &
NODE=$!
trap 'kill $NODE 2>/dev/null || true' EXIT
for _ in $(seq 1 40); do
  grep -q "node is ready" "$LOG" 2>/dev/null && break
  sleep 1
done
sleep 2
curl -s --max-time 3 "$RPC/status" > /dev/null || { echo "node failed to start"; tail -20 "$LOG"; exit 1; }
echo "   rpc $RPC · gnoweb $WEB"

addr_of() { gnokey list -home "$WORK/keys" -insecure-password-stdin < "$PW" | sed -n "s/.*$1 (local) *- addr: \(g1[a-z0-9]*\).*/\1/p"; }
ALICE=$(addr_of alice); BOB=$(addr_of bob); CAROL=$(addr_of carol); DAVE=$(addr_of dave)

echo
echo "== deploy"
python3 scripts/deploy.py --profile local --address g1k6cl2huxpps9fxls8tqyxknvl7fgq9hua3f2yt \
  | grep -vE '^\s*$' | head -20

call() {
  key=$1; fn=$2; shift 2
  printf '   %-8s %-9s ' "$key" "$fn"
  gnokey maketx call -home "$WORK/keys" -insecure-password-stdin \
    -pkgpath "$REALM" -func "$fn" "$@" \
    -gas-fee 1000000ugnot -gas-wanted 20000000 -broadcast \
    -chainid dev -remote "$RPC" "$key" < "$PW" 2>&1 \
    | grep -E 'TX HASH|Data:|Error' | head -2 | tr '\n' ' '
  echo
}

echo
echo "== open a draw: entries close in 30s, reveal window 30s, 2 winners"
call alice Create -args "FairDrop local demo" -args "2 GNOT + a mug" -args 2 -args 3 -args 30 -args 30

seal_json=$(python3 - "$REALM" "$ALICE" "$BOB" "$CAROL" "$DAVE" <<'PY'
import hashlib, sys
realm, alice, bob, carol, dave = sys.argv[1:6]
domain = realm + "#1"
for name, addr, weight, secret in [
    ("alice", alice, 1, "alice-secret-0123456789abcdef"),
    ("bob",   bob,   2, "bob-secret-0123456789abcdef01"),
    ("carol", carol, 1, "carol-secret-0123456789abcdef"),
    ("dave",  dave,  1, "dave-secret-0123456789abcdef0"),
]:
    seal = hashlib.sha256(f"fairdrop/seal/v1|{domain}|{addr}|{weight}|{secret}".encode()).hexdigest()
    print(f"{name} {seal} {weight}")
PY
)
SEAL_ALICE=$(echo "$seal_json" | sed -n 's/^alice //p' | cut -d" " -f1)
SEAL_BOB=$(echo "$seal_json" | sed -n 's/^bob //p' | cut -d" " -f1)
SEAL_CAROL=$(echo "$seal_json" | sed -n 's/^carol //p' | cut -d" " -f1)
SEAL_DAVE=$(echo "$seal_json" | sed -n 's/^dave //p' | cut -d" " -f1)

echo
echo "== seal four tickets (bob carries weight 2 by the organizer's vouch)"
call alice Vouch -args 1 -args "$BOB" -args 2
call alice Register -args 1 -args "$SEAL_ALICE" -args 1
call bob Register -args 1 -args "$SEAL_BOB" -args 2
call carol Register -args 1 -args "$SEAL_CAROL" -args 1
call dave Register -args 1 -args "$SEAL_DAVE" -args 1

echo
echo "== entries close; wait out the window"
sleep 31

echo "== reveal (dave never does: his ticket forfeits)"
call alice Reveal -args 1 -args "alice-secret-0123456789abcdef"
call bob Reveal -args 1 -args "bob-secret-0123456789abcdef01"
call carol Reveal -args 1 -args "carol-secret-0123456789abcdef"

echo
echo "== reveal window ends"
sleep 32

echo "== draw (dave pays the gas, anyone may)"
call dave Draw -args 1

echo
echo "== independent verification (no trust in the realm's pages)"
python3 scripts/verify.py --rpc "$RPC" --realm "$REALM" --id 1

echo
echo "== the pages"
for path in "" ":event/1" ":event/1/verify" ":event/1/receipt/1" ":create"; do
  url="$WEB/${REALM#gno.land/}$path"
  code=$(curl -s -o "$WORK/page.html" -w '%{http_code}' --max-time 10 "$url")
  title=$(grep -o '<title>[^<]*' "$WORK/page.html" | head -1 | cut -c8-)
  echo "   $code  $url  ($title)"
done

echo
echo "== proof blob from the chain"
gnokey query vm/qeval -data "$REALM.Proof(1)" -remote "$RPC" -home "$WORK/keys" -insecure-password-stdin < "$PW" | head -c 600
echo

kill $NODE 2>/dev/null || true
wait $NODE 2>/dev/null || true
echo
echo "ok — the node and every key it used are gone with $WORK"
