# By default script-to-address creates a P2SH address (hash of the script).
P2SH_ADDR=$(bcutil script-to-address "$P2PKH_SCRIPT")
echo "$P2SH_ADDR"
bcutil address-decode "$P2SH_ADDR"
# Sample output:
# 34eDSZMWKzoJ93dfWm6Sa4FwBUhB5HgAVx
# {
#   "address" : "34eDSZMWKzoJ93dfWm6Sa4FwBUhB5HgAVx",
#   "hash" : "2060be68f66ab5f19a3b3c10fda3df68fb553232",
#   "mainnet" : true,
#   "script" : true
# }

# With witnessV0 it creates a P2WSH (32-byte script hash) bech32 address:
bcutil script-to-address -s witnessV0 "$P2PKH_SCRIPT"
# Sample output:
# bc1qd26r47297ltuw7p7ungpy3p9u6w37nuwl0kmfd9csumdejm9jtwq7m6hkd

# For Taproot script trees (witnessV1), pass the internal key with --pubkey and script leaves:
bcutil script-to-address -s witnessV1 --pubkey "$PUBLIC_KEY" "$P2PKH_SCRIPT"
# Sample output:
# bc1p68t9h67hpzagahhtw72vjc32w33fnejwwmqaxm9thjncqqlmrxgshauhke
