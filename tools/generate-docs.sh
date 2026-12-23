#!/bin/bash
#
# Generates the combined DocC site into $WWW_ROOT.
#
# The `Bitcoin` umbrella target is deliberately not documented: on Linux it triggers a compiler
# cycle that leaves the site empty. The package-wide articles, tutorials and theme files live in
# the documentation-only `SwiftBitcoin` target instead.

set -euo pipefail

: "${WWW_ROOT:?WWW_ROOT must be set to the output directory}"

SHARED_CATALOG=src/swift-bitcoin/Documentation.docc

MODULE_DIRS=(
    bitcoin-crypto
    bitcoin-base
    bitcoin-miniscript
    bitcoin-wallet
    bitcoin-psbt
    bitcoin-blockchain
    bitcoin-transport
    bitcoin-rpc
    bitcoin-node
    bitcoin-utility
)

# Remove the copied theme files from the module catalogs, also when generation fails.
cleanup() {
    for dir in "${MODULE_DIRS[@]}"; do
        rm -f "src/$dir/Documentation.docc/header.html" "src/$dir/Documentation.docc/theme-settings.json"
    done
}
trap cleanup EXIT

# Give every module catalog the shared theme settings and header.
for dir in "${MODULE_DIRS[@]}"; do
    catalog="src/$dir/Documentation.docc"
    rm -f "$catalog/theme-settings.json" "$catalog/header.html"
    cp "$SHARED_CATALOG/theme-settings.json" "$catalog/"
    ln -s "../../swift-bitcoin/Documentation.docc/header.html" "$catalog/"
done

rm -rf "$WWW_ROOT"
mkdir -p "$WWW_ROOT"

swift package \
    --allow-writing-to-directory "$WWW_ROOT" \
    generate-documentation \
    --target SwiftBitcoin \
    --target BitcoinCrypto \
    --target BitcoinBase \
    --target BitcoinBlockchain \
    --target BitcoinMiniscript \
    --target BitcoinWallet \
    --target BitcoinPSBT  \
    --target BitcoinTransport \
    --target BitcoinRPC \
    --target BitcoinNode \
    --target BitcoinUtility \
    --disable-indexing \
    --symbol-graph-minimum-access-level internal \
    --transform-for-static-hosting \
    --hosting-base-path docs \
    --source-service github --source-service-base-url https://github.com/swift-bitcoin/swift-bitcoin/blob/develop \
    --checkout-path "$PWD" \
    --experimental-enable-custom-templates \
    --enable-experimental-combined-documentation \
    --output-path "$WWW_ROOT"

# Additional options:
#
#     --exclude-extended-types
#     --enable-experimental-external-link-support
