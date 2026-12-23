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
    bitcoin-miniscript-builder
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

TARGETS=(
    SwiftBitcoin
    BitcoinCrypto
    BitcoinBase
    BitcoinBlockchain
    BitcoinMiniscript
    BitcoinMiniscriptBuilder
    BitcoinWallet
    BitcoinPSBT
    BitcoinTransport
    BitcoinRPC
    BitcoinNode
    BitcoinUtility
)
TARGET_ARGS=()
for target in "${TARGETS[@]}"; do
    TARGET_ARGS+=(--target "$target")
done

rm -rf "$WWW_ROOT"
mkdir -p "$WWW_ROOT"

swift package \
    --allow-writing-to-directory "$WWW_ROOT" \
    generate-documentation \
    "${TARGET_ARGS[@]}" \
    --disable-indexing \
    --symbol-graph-minimum-access-level internal \
    --transform-for-static-hosting \
    --hosting-base-path docs \
    --source-service github --source-service-base-url https://github.com/swift-bitcoin/swift-bitcoin/blob/develop \
    --checkout-path "$PWD" \
    --experimental-enable-custom-templates \
    --enable-experimental-combined-documentation \
    --output-path "$WWW_ROOT"

# Merge the per-module archives again, because the plugin can't pass options to `docc merge`: show
# the modules as a list on the package landing page. Name and kind are the plugin's defaults.
# Only this run's targets are merged, since the plugin keeps archives from earlier runs.
DOCC="${DOCC_EXEC:-$(xcrun --find docc 2>/dev/null || command -v docc)}"
INTERMEDIATES=.build/plugins/Swift-DocC/outputs/intermediates
ARCHIVES=()
for target in "${TARGETS[@]}"; do
    ARCHIVES+=("$INTERMEDIATES/$target.doccarchive")
done

rm -rf "$WWW_ROOT"
"$DOCC" merge "${ARCHIVES[@]}" \
    --synthesized-landing-page-name swift-bitcoin \
    --synthesized-landing-page-kind Package \
    --synthesized-landing-page-topics-style list \
    --output-path "$WWW_ROOT"

# Additional options:
#
#     --exclude-extended-types
#     --enable-experimental-external-link-support
