#!/usr/bin/env bash
# Deploy Uhodl to the Gno.land Onyx testnet under your own address.
#
# Usage:   ./deploy.sh <your-g1-address> <gnokey-key-name> [version]
# Example: ./deploy.sh g1abc...xyz mykey v1
#
# Add DRY_RUN=1 in front to simulate without broadcasting:
#          DRY_RUN=1 ./deploy.sh g1abc...xyz mykey
set -euo pipefail

ADDR="${1:?your g1 address}"
KEY="${2:?your gnokey key name}"
VERSION="${3:-v1}"

CHAIN_ID="onyx-1"
REMOTE="https://rpc.onyx.testnets.gno.land:443"
PKGPATH="gno.land/r/${ADDR}/uhodl/${VERSION}"
LOCAL_PATH="gno.land/r/uhodl/v0"

HERE="$(cd "$(dirname "$0")" && pwd)"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

# Copy the realm without its tests (they stay in the repo) and set its path.
cp "$HERE"/realm/*.gno "$HERE"/realm/gnomod.toml "$BUILD"/
rm -f "$BUILD"/*_test.gno
sed -i.bak "s#${LOCAL_PATH}#${PKGPATH}#g" "$BUILD"/gnomod.toml && rm -f "$BUILD"/*.bak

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
echo "  https://onyx.testnets.gno.land/r/${ADDR}/uhodl/${VERSION}"
