# Legacy P2PKH locking script: OP_DUP OP_HASH160 <20-byte push> <hash> OP_EQUALVERIFY OP_CHECKSIG
P2PKH_SCRIPT="76a914${PUBKEY_HASH}88ac"

bcutil script-decode "$P2PKH_SCRIPT"
# OP_DUP OP_HASH160 75b7afd8bcbd37ed48c67e52bb3f11d48ce927a4 OP_EQUALVERIFY OP_CHECKSIG

# SegWit v0 P2WPKH script (OP_0 followed by a 20-byte push):
bcutil script-decode --version witnessV0 "0014${PUBKEY_HASH}"
# 0 75b7afd8bcbd37ed48c67e52bb3f11d48ce927a4
