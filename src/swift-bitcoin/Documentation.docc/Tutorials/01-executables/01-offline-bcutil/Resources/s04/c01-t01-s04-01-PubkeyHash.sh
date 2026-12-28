PUBKEY_HASH=$(bcutil address-decode "$LEGACY_ADDR" | sed -n 's/.*"hash" : "\([0-9a-f]*\)".*/\1/p')
echo "$PUBKEY_HASH"
# Sample output (40 hex characters = 20-byte Hash160):
# 75b7afd8bcbd37ed48c67e52bb3f11d48ce927a4
