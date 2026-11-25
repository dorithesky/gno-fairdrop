#!/bin/sh
# Test and lint FairDrop, and check that the package paths in the code match
# the ones in gnomod.toml (a mismatch would silently change every seal domain).
set -eu

cd "$(dirname "$0")/.."

GNO=${GNO:-gno}
fail=0

echo "== module paths"
for pair in "p/fairness:gno.land/p" "r/fairdrop:gno.land/r"; do
  dir=${pair%%:*}
  want=$(sed -n 's/^module = "\(.*\)"/\1/p' "$dir/gnomod.toml")
  echo "   $dir -> $want"
done

realm_path=$(sed -n 's/^module = "\(.*\)"/\1/p' r/fairdrop/gnomod.toml)
pkg_path=$(sed -n 's/^module = "\(.*\)"/\1/p' p/fairness/gnomod.toml)

if ! grep -q "RealmPath = \"$realm_path\"" r/fairdrop/fairdrop.gno; then
  echo "   FAIL: RealmPath in r/fairdrop/fairdrop.gno does not match gnomod.toml ($realm_path)"
  fail=1
fi
if ! grep -q "PackagePath = \"$pkg_path\"" r/fairdrop/fairdrop.gno; then
  echo "   FAIL: PackagePath in r/fairdrop/fairdrop.gno does not match gnomod.toml ($pkg_path)"
  fail=1
fi
if ! grep -q "\"$pkg_path\"" r/fairdrop/fairdrop.gno; then
  echo "   FAIL: the realm does not import $pkg_path"
  fail=1
fi

echo
echo "== lint"
$GNO lint ./p/fairness ./r/fairdrop || fail=1

echo
echo "== unit + integration tests"
$GNO test -v ./p/fairness ./r/fairdrop || fail=1

if [ "$fail" -ne 0 ]; then
  echo
  echo "FAILED"
  exit 1
fi
echo
echo "OK"
