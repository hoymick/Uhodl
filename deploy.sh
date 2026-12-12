#!/usr/bin/env bash
# Deploy Uhodl (or its Gift Jar example) to the Gno.land Onyx testnet under
# your own address.
#
# Usage:   ./deploy.sh <your-g1-address> <gnokey-key-name> [version] [giftjar]
#
#   ./deploy.sh g1abc...xyz mykey v4            deploys gno.land/r/<addr>/uhodl/v4
#   ./deploy.sh g1abc...xyz mykey v4 giftjar    deploys gno.land/r/<addr>/giftjar,
#                                               wired to uhodl/v4
#
# Add DRY_RUN=1 in front to simulate without broadcasting.
set -euo pipefail

ADDR="${1:?your g1 address}"
KEY="${2:?your gnokey key name}"
VERSION="${3:-v1}"
WHAT="${4:-uhodl}"

CHAIN_ID="onyx-1"
REMOTE="https://rpc.onyx.testnets.gno.land:443"
UHODL_PATH="gno.land/r/${ADDR}/uhodl/${VERSION}"

HERE="$(cd "$(dirname "$0")" && pwd)"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

if [[ "$WHAT" == "giftjar" ]]; then
  PKGPATH="gno.land/r/${ADDR}/giftjar"
  SRC="$HERE/giftjar"
else
  PKGPATH="$UHODL_PATH"
  SRC="$HERE/realm"
fi

# Copy the package without its tests (they stay in the repo) and set its
# path, plus the path of the Uhodl realm it imports.
cp "$SRC"/*.gno "$SRC"/gnomod.toml "$BUILD"/
rm -f "$BUILD"/*_test.gno
sed -i.bak \
  -e "s#gno.land/r/uhodl/giftjar#${PKGPATH}#g" \
  -e "s#gno.land/r/uhodl/v0#${UHODL_PATH}#g" \
  -e "s#g1pt0p4lsrp3qtm4wq30rvslggyjngagv6vw6qaw#${ADDR}#g" \
  "$BUILD"/*.gno "$BUILD"/gnomod.toml
rm -f "$BUILD"/*.bak

SIMULATE="test"
if [[ "${DRY_RUN:-0}" == "1" ]]; then
  SIMULATE="only"
  echo "Dry run: simulating only, nothing is broadcast."
fi

echo "Deploying ${PKGPATH} to ${CHAIN_ID}..."
gnokey maketx addpkg \
  -pkgpath "$PKGPATH" \
  -pkgdir "$BUILD" \
  -gas-fee 100000ugnot \
  -gas-wanted 90000000 \
  -max-deposit 25000000ugnot \
  -simulate "$SIMULATE" \
  -chainid "$CHAIN_ID" \
  -remote "$REMOTE" \
  "$KEY"

echo
echo "Done. Open it (it can take a few seconds to be enabled):"
echo "  https://onyx.testnets.gno.land/${PKGPATH#gno.land/}"
