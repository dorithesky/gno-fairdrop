#!/bin/sh
# Generate a secret and the seal that commits to it.
#
#   scripts/seal.sh <realm-path> <draw-id> <your-g1-address> [weight]
#
# Prints the two values an entrant needs: the secret (keep it until the reveal
# window, it is the only thing that can open the seal) and the seal (publish it
# with Register). Weight is 1 unless the organizer vouched for more.
set -eu

if [ $# -lt 3 ]; then
  sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
fi

REALM=$1
ID=$2
ADDR=$3
WEIGHT=${4:-1}

SECRET=${SECRET:-$(openssl rand -hex 32)}
DOMAIN="${REALM}#${ID}"
PAYLOAD="fairdrop/seal/v1|${DOMAIN}|${ADDR}|${WEIGHT}|${SECRET}"
SEAL=$(printf '%s' "$PAYLOAD" | sha256sum | cut -d' ' -f1)

cat <<EOF
realm    ${REALM}
draw     #${ID}   (domain ${DOMAIN})
entrant  ${ADDR}
weight   ${WEIGHT}

SECRET   ${SECRET}
SEAL     ${SEAL}

Keep the secret until the reveal window, then run:

  gnokey maketx call -pkgpath ${REALM} -func Reveal \\
    -args ${ID} -args "${SECRET}" \\
    -gas-fee 1000000ugnot -gas-wanted 5000000 -broadcast \\
    -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 YOUR_KEY

If the secret is lost the ticket cannot be revealed and does not count.
EOF
